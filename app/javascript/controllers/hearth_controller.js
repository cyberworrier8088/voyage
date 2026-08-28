import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"

// The hearth: a Doom-style fire, rendered as ASCII.
//
// Grid holds heat (Uint8Array), not characters. Each frame, every cell pulls
// heat from the cell below, losing some and drifting sideways, so heat rises
// and frays into tongues; heat indexes a density ramp for the character. Color
// is a CSS gradient behind the text, clipped to it — one textContent write per
// frame instead of thousands of colored spans. Sparks are a separate layer
// since the flame layer has no color of its own and a spark drawn into it
// would vanish past where the gradient ends.
//
// Cost is O(cells) per frame and cells scale with viewport area, so a few
// things keep it cheap:
//   1. IntersectionObserver stops the loop off-screen; Page Visibility API
//      stops it in a background tab.
//   2. Grid is capped at a cell budget (halved on low-core/low-memory
//      devices); over budget, glyphs scale up to compensate.
//   3. `step` draws one 32-bit random word per cell and slices three
//      decisions from its bit fields instead of 3x Math.random().
//   4. Both layers render through preallocated Uint16Array frame buffers,
//      decoded in chunks, instead of building strings char by char.
//   5. A governor drops frame rate if a frame is actually taking too long.
export default class extends Controller {
  static targets = ["canvas", "sparks"]
  static values = {
    fps: { type: Number, default: 24 },
    // Fraction of frame height the flame climbs to; peak heat is derived from
    // this since decay is per-row. .hearth__flames's gradient stops are tuned
    // against this number too — move one, move the other.
    reach: { type: Number, default: 0.55 }
  }

  // Mean heat lost per row (mean of a uniform draw over 0..3); peak heat derives from it.
  static DECAY = 1.5

  // Padded with blanks at the low end so cool cells drop out (gaps between
  // tongues instead of a solid wall); mixed letterforms so it reads as embers.
  static RAMP = "  ..':;i!ltfxXO0#%@"

  static SPARK_RAMP = "*+=:.'"

  // Ceiling, not a target — caps a frantic mouse from growing the pool unbounded.
  static MAX_SPARKS = 240

  // Sparks per click: enough to read as a pop, small enough that rapid clicks
  // don't blow the whole budget before the first batch dies.
  static BURST = 20

  // Cell cap regardless of viewport size; over budget, glyphs scale up to
  // compensate (a 1440p monitor asks for ~45,000 at the CSS font size).
  static CELL_BUDGET = 30_000
  static LOW_END_CELL_BUDGET = 13_000

  // ms before the governor steps in; well under the ~41ms a 24fps frame gets,
  // since this shares the main thread with scrolling.
  static FRAME_BUDGET = 7
  // Fallback rates; never climbs back up (speeding up then slowing down reads worse).
  static FALLBACK_FPS = [ 15, 10 ]

  // String.fromCharCode.apply takes the buffer in chunks to avoid blowing the
  // argument limit on a large grid.
  static DECODE_CHUNK = 4096

  // Elements the fire should stay quiet around (sparks shouldn't land on
  // controls or the wordmark).
  static QUIET = ".hearth__wordmark, input, button, a"

  connect() {
    this.onResize = this.debounce(() => this.reset(), 150)
    window.addEventListener("resize", this.onResize)
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.addEventListener("visibilitychange", this.onVisibilityChange)
    this.element.addEventListener("pointermove", this.onPointerMove)
    this.element.addEventListener("pointerleave", this.onPointerLeave)
    this.element.addEventListener("click", this.onClick)

    // rootMargin gives the fire a moment to relight before scrolling back into view.
    this.onScreen = true
    if (typeof IntersectionObserver === "function") {
      this.onScreen = false
      this.observer = new IntersectionObserver(this.onIntersect, { rootMargin: "120px" })
      this.observer.observe(this.element)
    }

    this.reset()
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.removeEventListener("visibilitychange", this.onVisibilityChange)
    this.element.removeEventListener("pointermove", this.onPointerMove)
    this.element.removeEventListener("pointerleave", this.onPointerLeave)
    this.element.removeEventListener("click", this.onClick)
    this.observer?.disconnect()
    cancelAnimationFrame(this.handle)
    clearTimeout(this.resizeTimer)
  }

  // System preference + in-page switch logic lives in settings.js; asked here rather than reimplemented.
  get animated() {
    return enabled(SETTINGS.hearth)
  }

  onSettingsChanged = () => this.reset()

  // --- Running or not ------------------------------------------------------

  onIntersect = (entries) => {
    this.onScreen = entries[entries.length - 1].isIntersecting
    this.sync()
  }

  onVisibilityChange = () => this.sync()

  // Single source of truth for whether the frame loop should be running
  // (setting, on-screen, tab visibility can each start/stop it).
  sync() {
    const shouldRun = this.animated && this.onScreen && !document.hidden

    if (!shouldRun) {
      cancelAnimationFrame(this.handle)
      this.handle = null
      return
    }
    if (this.handle) return

    this.lastFrame = 0
    this.handle = requestAnimationFrame(this.tick)
  }

  // --- Pointer -----------------------------------------------------------

  quiet(event) {
    return !!event.target.closest?.(this.constructor.QUIET)
  }

  onPointerMove = (event) => {
    if (this.quiet(event)) return this.onPointerLeave()

    const box = this.element.getBoundingClientRect()
    this.pointerCol = (event.clientX - box.left) / this.charWidth
    this.pointerRow = (event.clientY - box.top) / this.lineHeight
    this.pointerInside = true
  }

  // Unlike hover, a click bursts sparks even in the empty sky (stir() is
  // gated to the flame's reach, this isn't).
  onClick = (event) => {
    if (!this.animated) return
    if (this.quiet(event)) return

    const box = this.element.getBoundingClientRect()
    this.burst((event.clientX - box.left) / this.charWidth,
               (event.clientY - box.top) / this.lineHeight)
  }

  onPointerLeave = () => {
    this.pointerInside = false
    // Forgotten so re-entering elsewhere doesn't read as one huge movement burst.
    this.lastCol = null
    this.lastRow = null
  }

  // --- Setup -------------------------------------------------------------

  reset() {
    cancelAnimationFrame(this.handle)
    this.handle = null
    this.measure()

    const cells = this.cols * this.rows
    const stride = this.cols + 1

    this.heat = new Uint8Array(cells)
    this.source = new Float32Array(this.cols).fill(1)
    this.scratch = new Float32Array(this.cols)
    this.sparks = []
    this.blankLine = " ".repeat(this.cols)
    this.sparksDrawn = false

    // Newlines are written once here rather than re-emitted every frame.
    this.frame = new Uint16Array(this.rows * stride)
    for (let y = 0; y < this.rows; y++) this.frame[y * stride + this.cols] = 10

    // 256-entry lookup table for heat byte -> char; rebuilt here since it depends on `peak`.
    const ramp = this.constructor.RAMP
    const scale = ramp.length / (this.peak + 1)
    this.glyph = new Uint16Array(256)
    for (let h = 0; h < 256; h++) {
      this.glyph[h] = ramp.charCodeAt(Math.min(ramp.length - 1, (h * scale) | 0))
    }

    // xorshift32; any non-zero seed works (zero is the one state it can't leave).
    this.seed = ((Math.random() * 0xffffffff) >>> 0) || 0x9e3779b9

    this.fps = this.fpsValue
    this.frameCost = 0
    this.fallback = 0

    // Grid just changed size, so the old cursor position would read as a jump.
    this.lastCol = null
    this.lastRow = null

    // Burned in synchronously (only up to `reach` rows) instead of letting the
    // fire climb one row per step, which would take seconds and look broken.
    const burnIn = Math.ceil(this.rows * this.reachValue) + 12
    for (let i = 0; i < burnIn; i++) this.step()
    this.render()

    // Animation off in settings still leaves this burnt-in frame on screen.
    this.interval = 1000 / this.fps
    this.sync()
  }

  // deviceMemory is Chromium-only and both signals are coarse — a hint, not a
  // measurement; the governor is what actually catches a struggling machine.
  get cellBudget() {
    const cores = navigator.hardwareConcurrency ?? 8
    const memory = navigator.deviceMemory ?? 8

    return cores <= 4 || memory <= 4
      ? this.constructor.LOW_END_CELL_BUDGET
      : this.constructor.CELL_BUDGET
  }

  // Measured rather than assumed: font size is a clamp() on viewport width
  // and the fallback face may differ from what was requested.
  measure() {
    // Reset to the stylesheet size first, not the last measured size, or
    // resizing down and back up ratchets the glyphs bigger each time.
    this.canvasTarget.style.fontSize = ""
    this.sparksTarget.style.fontSize = ""
    this.sizeGrid()

    // Over budget: scale glyphs up by sqrt(overshoot) (cells scale as area)
    // and re-measure against what the browser actually applied.
    const budget = this.cellBudget
    if (this.cols * this.rows > budget) {
      const overshoot = Math.sqrt((this.cols * this.rows) / budget)
      const size = parseFloat(getComputedStyle(this.canvasTarget).fontSize) * overshoot
      // Both layers must share identical metrics or sparks drift off the fire.
      this.canvasTarget.style.fontSize = `${size}px`
      this.sparksTarget.style.fontSize = `${size}px`
      this.sizeGrid()
    }

    // rows × reach × DECAY: how much heat a tongue needs to survive that many rows.
    const climb = this.rows * this.reachValue * this.constructor.DECAY
    this.peak = Math.min(255, Math.max(12, Math.round(climb)))
  }

  sizeGrid() {
    const probe = document.createElement("span")
    probe.textContent = "0".repeat(100)
    probe.style.cssText = "position:absolute;visibility:hidden;white-space:pre"
    this.canvasTarget.appendChild(probe)
    this.charWidth = probe.getBoundingClientRect().width / 100
    probe.remove()

    this.lineHeight = parseFloat(getComputedStyle(this.canvasTarget).lineHeight)
    const box = this.element.getBoundingClientRect()

    this.cols = Math.max(24, Math.ceil(box.width / this.charWidth) + 1)
    this.rows = Math.max(16, Math.ceil(box.height / this.lineHeight) + 1)
  }

  // --- Simulation --------------------------------------------------------

  tick = (now) => {
    this.handle = requestAnimationFrame(this.tick)
    if (now - this.lastFrame < this.interval) return
    this.lastFrame = now

    const started = performance.now()

    // sin(), not random: a slow lean one way then the other reads as alive; symmetric noise reads as static.
    const wind = Math.sin(now / 3400) * 0.8

    this.step(wind)
    this.stir()
    this.driftSparks(wind)

    this.render()
    this.renderSparks()

    this.govern(performance.now() - started)
  }

  // Cost is smoothed hard before it's believed, since a single expensive
  // frame is usually something else on the page (a font landing, an image
  // decoding). Only steps down, never back up.
  govern(cost) {
    this.frameCost = this.frameCost ? this.frameCost * 0.9 + cost * 0.1 : cost

    const fallbacks = this.constructor.FALLBACK_FPS
    if (this.fallback >= fallbacks.length) return
    if (this.frameCost <= this.constructor.FRAME_BUDGET) return

    this.fps = fallbacks[this.fallback++]
    this.interval = 1000 / this.fps
    // Reset so the next step down judges the new rate, not the old one.
    this.frameCost = 0
  }

  // --- Pointer interaction -----------------------------------------------

  // Spark emission is driven from the frame loop, not pointermove, since
  // pointermove's rate varies with the device and a high-polling mouse would
  // otherwise produce a firehose of sparks.
  stir() {
    if (!this.pointerInside) return

    const { cols, rows, heat, peak } = this
    const col = this.pointerCol
    const row = this.pointerRow

    // Gated on the flame's geometric reach, not injected heat, to stay
    // open-loop — otherwise a puff could sustain itself in the empty sky.
    if (row < rows * (1 - this.reachValue) - 2) return

    const speed = Math.hypot(col - (this.lastCol ?? col), row - (this.lastRow ?? row))
    const dx = col - (this.lastCol ?? col)
    this.lastCol = col
    this.lastRow = row

    const cx = Math.round(col)
    const cy = Math.round(row)
    const shove = (peak * 0.75) | 0
    for (let y = cy - 1; y <= cy + 1; y++) {
      if (y < 0 || y >= rows) continue
      for (let x = cx - 2; x <= cx + 2; x++) {
        if (x < 0 || x >= cols) continue
        const index = y * cols + x
        if (heat[index] < shove) heat[index] = shove
      }
    }

    const count = Math.min(6, 1 + Math.round(speed / 2))
    for (let i = 0; i < count; i++) this.emitSpark(cx, cy, dx)
  }

  emitSpark(col, row, drag) {
    if (this.sparks.length >= this.constructor.MAX_SPARKS) return

    const life = 26 + ((Math.random() * 26) | 0)
    this.sparks.push({
      x: col + (Math.random() - 0.5) * 5,
      y: row + (Math.random() - 0.5) * 2,
      // drag flings sparks sideways with cursor speed, so a drag trails them behind.
      vx: (Math.random() - 0.5) * 1.6 + drag * 0.3,
      vy: -(0.4 + Math.random() * 1.1),
      life,
      maxLife: life
    })
  }

  // Angles spread over the upper half only, to read as a struck pop rather
  // than the fire's own updraught; vx is stretched since cells are taller than wide.
  burst(col, row) {
    const { sparks } = this

    for (let i = 0; i < this.constructor.BURST; i++) {
      if (sparks.length >= this.constructor.MAX_SPARKS) return

      const angle = Math.PI * (0.1 + Math.random() * 0.8)
      const speed = 0.6 + Math.random() * 1.5
      const life = 20 + ((Math.random() * 26) | 0)

      sparks.push({
        x: col,
        y: row,
        vx: Math.cos(angle) * speed * 1.5,
        vy: -Math.sin(angle) * speed,
        life,
        maxLife: life
      })
    }
  }

  driftSparks(wind) {
    const { cols, rows, sparks } = this

    for (let i = sparks.length - 1; i >= 0; i--) {
      const spark = sparks[i]
      spark.x += spark.vx + wind * 0.35
      spark.y += spark.vy
      spark.vy += 0.022 // it runs out of lift and starts to fall back
      spark.vx *= 0.985
      spark.life--

      const spent = spark.life <= 0
      const gone = spark.x < 0 || spark.x >= cols || spark.y < 0 || spark.y >= rows
      if (spent || gone) sparks.splice(i, 1)
    }
  }

  step(wind = 0) {
    const { cols, rows, heat, peak } = this

    this.stokeSource()

    const source = (rows - 1) * cols
    for (let x = 0; x < cols; x++) heat[source + x] = (peak * this.source[x]) | 0

    const lean = Math.sign(wind)
    // Gust test is `random() < |wind|`, pre-scaled to the 14-bit field below so no float math in the loop.
    const gustOdds = Math.abs(wind) * 0x4000

    // Innermost loop, ~1M calls/sec. seed is a local (stays in a register,
    // written back once) rather than a field. One xorshift32 word answers all
    // three per-cell questions from disjoint bit fields: low 2 bits = decay
    // (0..3, matching DECAY=1.5), next 16 = sideways drift, top 14 = gust
    // test — replacing 3x Math.random() per cell, previously the hottest path.
    let seed = this.seed

    // Top-down (read row y, write y-1) so heat travels the full height in one
    // pass — iterating bottom-up would build tongues over multiple frames
    // instead, reading as thin static threads.
    for (let y = 1; y < rows; y++) {
      const above = (y - 1) * cols
      const here = y * cols

      for (let x = 0; x < cols; x++) {
        seed ^= seed << 13; seed >>>= 0
        seed ^= seed >>> 17
        seed ^= seed << 5; seed >>>= 0

        const drift = ((((seed >>> 2) & 0xffff) * 3) >>> 16) - 1
        const gust = (seed >>> 18) < gustOdds ? lean : 0
        const targetX = x + drift + gust
        if (targetX < 0 || targetX >= cols) continue

        const cooled = heat[here + x] - (seed & 3)
        heat[above + targetX] = cooled > 0 ? cooled : 0
      }
    }

    this.seed = seed
  }

  // Per-column intensity at the base. Each column random-walks and is
  // smoothed against its neighbors rather than re-rolled per frame (which
  // would average out into a flat sheet); the equilibrium is broad hot/cold
  // bands drifting over seconds — the tongues. Only `cols` wide, so plain
  // Math.random() is fine here; step()'s bit-slicing wouldn't pay off at this size.
  stokeSource() {
    const { cols, source, scratch } = this

    for (let x = 0; x < cols; x++) {
      const walked = source[x] + (Math.random() - 0.5) * 0.22
      source[x] = walked < 0.28 ? 0.28 : walked > 1 ? 1 : walked
    }

    for (let x = 0; x < cols; x++) {
      const left = source[x === 0 ? 0 : x - 1]
      const right = source[x === cols - 1 ? x : x + 1]
      scratch[x] = (left + source[x] * 2 + right) / 4
    }

    source.set(scratch)
  }

  // No string built until the whole frame is ready — building char by char
  // would generate garbage fast enough to cause hitching on weak devices.
  render() {
    const { cols, rows, heat, frame, glyph } = this
    const stride = cols + 1

    for (let y = 0; y < rows; y++) {
      const row = y * cols
      const out = y * stride
      for (let x = 0; x < cols; x++) frame[out + x] = glyph[heat[row + x]]
    }

    // -1: drop the trailing newline after the last row, or the grid pushes up by one.
    this.canvasTarget.textContent = this.decode(frame, rows * stride - 1)
  }

  // Only rows holding a spark get built; others reuse one cached blank string.
  renderSparks() {
    const { cols, rows, sparks, blankLine } = this

    if (sparks.length === 0) {
      if (this.sparksDrawn) {
        this.sparksTarget.textContent = ""
        this.sparksDrawn = false
      }
      return
    }

    const ramp = this.constructor.SPARK_RAMP
    const byRow = new Map()

    for (const spark of sparks) {
      const y = spark.y | 0
      const x = spark.x | 0
      if (y < 0 || y >= rows || x < 0 || x >= cols) continue

      const age = 1 - spark.life / spark.maxLife
      const char = ramp[Math.min(ramp.length - 1, (age * ramp.length) | 0)]

      const row = byRow.get(y)
      if (row) row.push([ x, char ])
      else byRow.set(y, [ [ x, char ] ])
    }

    const lines = new Array(rows).fill(blankLine)
    for (const [ y, hits ] of byRow) {
      hits.sort(byColumn)

      let line = ""
      let at = 0
      for (const [ x, char ] of hits) {
        // Two sparks can land in the same cell; the second would otherwise
        // slice backwards and duplicate the run between them.
        if (x < at) continue
        line += blankLine.slice(at, x) + char
        at = x + 1
      }
      lines[y] = line + blankLine.slice(at)
    }

    this.sparksTarget.textContent = lines.join("\n")
    this.sparksDrawn = true
  }

  // --- Utilities ---------------------------------------------------------

  decode(buffer, length) {
    const chunk = this.constructor.DECODE_CHUNK
    let out = ""

    for (let i = 0; i < length; i += chunk) {
      out += String.fromCharCode.apply(null, buffer.subarray(i, Math.min(i + chunk, length)))
    }

    return out
  }

  debounce(fn, wait) {
    return () => {
      clearTimeout(this.resizeTimer)
      this.resizeTimer = setTimeout(fn, wait)
    }
  }
}

const byColumn = (a, b) => a[0] - b[0]
