import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"

// The hearth: a Doom-style fire, rendered as ASCII.
//
// The grid holds heat, not characters. Every frame each cell pulls from the
// cell below it, losing a little heat and drifting sideways, so heat rises and
// frays into tongues. Characters are the last step: heat indexes a density
// ramp. Colour is not in the markup at all: a CSS gradient sits behind
// the text and is clipped to it, so a character's colour follows its height up
// the flame. That means one textContent write per frame instead of thousands
// of coloured spans, which is what makes this cheap enough to leave running.
//
// Sparks are a second layer rather than more characters in the first, because
// the flame layer has no colour of its own, so a spark drawn into it would be
// invisible the moment it rose past the point where the gradient runs out.
//
// --- On cost -------------------------------------------------------------
//
// Everything here is O(cells) per frame, and cells scale with the *area* of
// the viewport, so a hero that is comfortable on a laptop is four times the
// work on a large monitor and lands on whatever phone shows up. Five things
// keep that in hand, in rough order of how much they matter:
//
//   1. The fire does not run when it cannot be seen. An IntersectionObserver
//      stops the loop once the visitor has scrolled down to the map, and the
//      Page Visibility API stops it in a background tab. Nothing else here
//      saves as much, because the alternative is 100% of the work for 0% of
//      the benefit.
//   2. The grid is capped at a cell budget rather than left to follow the
//      viewport. Over budget, the glyphs are scaled up until it fits: a
//      slightly coarser fire, which is a far better trade than a fine one at
//      six frames a second. The budget is halved on a device that reports
//      few cores or little memory.
//   3. `step` draws one 32-bit random word per cell and slices three decisions
//      out of its bit fields, instead of calling `Math.random()` three times.
//      It is the innermost loop in the whole page.
//   4. Both layers render through preallocated `Uint16Array` frame buffers
//      decoded in chunks, rather than building strings a character at a time.
//      Same pixels, a fraction of the garbage.
//   5. A governor watches how long a frame actually takes and drops the frame
//      rate if the device cannot keep up, which is the only one of these that
//      responds to the machine in front of it rather than to a guess about it.
export default class extends Controller {
  static targets = ["canvas", "sparks"]
  static values = {
    fps: { type: Number, default: 24 },
    // How far up the frame the flame should climb, as a fraction of its
    // height. Peak heat is derived from this rather than fixed, because decay
    // is per *row*, and a fixed peak makes the fire fill a short viewport and
    // look like a skyline in a tall one.
    // `.hearth__flames`'s gradient stops are placed against this number: the
    // ramp has to be spent by the time the flame dies or the top of the fire
    // renders as dark maroon noise. Move one, move the other. `.hearth__dim`
    // ramps in against it too.
    reach: { type: Number, default: 0.55 }
  }

  // Mean heat lost per row, i.e. the mean of a uniform draw over 0..3. Peak
  // heat is derived from it, so the two have to stay in step.
  static DECAY = 1.5

  // The low end is padded with blanks so cool cells drop out entirely. Without
  // that the whole flame stays lit and reads as a wall of text rather than as
  // fire with gaps between the tongues.
  //
  // Sparse at the tip, dense at the base. Mixed letterforms rather than a pure
  // symbol ramp, so they read as embers rather than as a gradient swatch.
  static RAMP = "  ..':;i!ltfxXO0#%@"

  // Bright while young, faint as it dies.
  static SPARK_RAMP = "*+=:.'"

  // A ceiling, not a target. Without it a frantic mouse can grow the pool
  // without bound and every frame gets more expensive than the last.
  static MAX_SPARKS = 240

  // Sparks per click. Enough to read as a pop, small enough that a drum roll of
  // clicks cannot spend the whole budget before the first batch dies.
  static BURST = 20

  // How many cells the fire is allowed to simulate, whatever size the viewport
  // is. A 1440p monitor asks for around 45,000 at the CSS font size; capping
  // here and scaling the glyphs up to compensate costs a little fineness in
  // the tongues and buys back a third of the per-frame work.
  static CELL_BUDGET = 30_000
  static LOW_END_CELL_BUDGET = 13_000

  // Frame budget before the governor steps in, in milliseconds. Well under the
  // ~41ms a 24fps frame gets: the fire is decoration sharing the main thread
  // with scrolling, and a hero that makes the page scroll badly is worse than
  // a slower fire.
  static FRAME_BUDGET = 7
  // Rates to fall back through. Never climbs back up. A fire that speeds up
  // and slows down again reads far worse than one that is simply slower.
  static FALLBACK_FPS = [ 15, 10 ]

  // `String.fromCharCode.apply` takes the buffer a chunk at a time; the whole
  // frame at once would blow the argument limit on a large grid.
  static DECODE_CHUNK = 4096

  // The fire is brushed by the *page*, not by the things sitting on it. Sparks
  // coming off the wordmark read as the logo catching light, and ones coming
  // off the email box land on top of what is being typed. Anything a visitor
  // is meant to read or aim at is quiet: the mark, and every control.
  static QUIET = ".hearth__wordmark, input, button, a"

  connect() {
    this.onResize = this.debounce(() => this.reset(), 150)
    window.addEventListener("resize", this.onResize)
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.addEventListener("visibilitychange", this.onVisibilityChange)
    this.element.addEventListener("pointermove", this.onPointerMove)
    this.element.addEventListener("pointerleave", this.onPointerLeave)
    this.element.addEventListener("click", this.onClick)

    // Keep scrolling and the hearth leaves the screen entirely, because the map below
    // it is a whole section tall. Left alone the fire carries on simulating
    // behind it at full cost for something nobody can see. The margin gives it
    // a moment to be burning again before it is scrolled back into view.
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

  // The system preference wins outright and the in-page switch can only take
  // motion away on top of it — both of which are settings.js's rule rather than
  // this file's, which is exactly why it is asked rather than reimplemented.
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

  // The single place that decides whether the frame loop should be turning.
  // Three separate things can stop it (the setting, scrolling past, a
  // backgrounded tab) and any of them changing has to be able to start it
  // again, which is only tractable if one method owns the answer.
  sync() {
    const shouldRun = this.animated && this.onScreen && !document.hidden

    if (!shouldRun) {
      cancelAnimationFrame(this.handle)
      this.handle = null
      return
    }
    if (this.handle) return

    // Nothing accumulates while paused, so there is no backlog to catch up on
    // the fire simply carries on from the frame it was left at.
    this.lastFrame = 0
    this.handle = requestAnimationFrame(this.tick)
  }

  // --- Pointer -----------------------------------------------------------

  // The wordmark and the controls are not the fire's to play with: crossing one
  // reads the same as leaving the section, so the puff and its sparks stop and
  // the last cursor position is forgotten. Without that forgetting, coming off
  // the far side of the email box is one huge frame of movement and spends the
  // whole spark budget at once.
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

  // A click is answered wherever it lands, including the empty sky where
  // `stir` deliberately stays quiet. Hovering reads as brushing the flames and
  // should only work where there are flames; a click is deliberate, so it gets
  // a pop of sparks either way.
  onClick = (event) => {
    // No frame loop when the fire is off, so nothing would ever draw the
    // sparks, and someone who asked for no motion did not ask for this.
    if (!this.animated) return
    // Nothing guards the menu panels or the toasts: both are fixed to the
    // viewport from the layout, so they are not descendants of this section and
    // a click on one never reaches this listener in the first place. The
    // wordmark and the controls *are* inside it, so they are named explicitly:
    // clicking into the email box should give you a cursor, not a firework.
    if (this.quiet(event)) return

    const box = this.element.getBoundingClientRect()
    this.burst((event.clientX - box.left) / this.charWidth,
               (event.clientY - box.top) / this.lineHeight)
  }

  onPointerLeave = () => {
    this.pointerInside = false
    // Forget where the cursor was. Otherwise re-entering the section on the
    // far side reads as one enormous frame of movement and dumps the whole
    // spark budget in a single burst.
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

    // Both layers are drawn into a buffer of character codes and decoded in one
    // go. The newlines never move, so they are written once here rather than
    // re-emitted every frame.
    this.frame = new Uint16Array(this.rows * stride)
    for (let y = 0; y < this.rows; y++) this.frame[y * stride + this.cols] = 10

    // Heat is a byte, so the whole heat-to-character decision collapses into a
    // 256-entry lookup: no multiply, no truncation, no string indexing in the
    // inner loop. Rebuilt here because it depends on `peak`, which depends on
    // how many rows there are.
    const ramp = this.constructor.RAMP
    const scale = ramp.length / (this.peak + 1)
    this.glyph = new Uint16Array(256)
    for (let h = 0; h < 256; h++) {
      this.glyph[h] = ramp.charCodeAt(Math.min(ramp.length - 1, (h * scale) | 0))
    }

    // xorshift32, seeded once. Cheaper than `Math.random()` and, more to the
    // point, one draw carries enough bits to answer every question a cell asks
    // see `step`. Any non-zero seed will do; zero is the one state it cannot
    // leave.
    this.seed = ((Math.random() * 0xffffffff) >>> 0) || 0x9e3779b9

    this.fps = this.fpsValue
    this.frameCost = 0
    this.fallback = 0

    // The grid just changed size, so the last cursor position is in the old
    // coordinate space and would read as a jump.
    this.lastCol = null
    this.lastRow = null

    // Heat climbs one row per step, so from a cold grid the fire takes a row's
    // worth of frames to reach full height, which is several seconds of a hero that
    // looks broken. Burn it in synchronously instead. Only the rows the flame
    // actually reaches need filling, which is what `reach` says, so this is a
    // good deal shorter than burning the full height and it happens twice in a
    // page's life: on connect, and on resize.
    const burnIn = Math.ceil(this.rows * this.reachValue) + 12
    for (let i = 0; i < burnIn; i++) this.step()
    this.render()

    // Still a fire, just not a moving one. Turning the animation off in the
    // front gate's settings leaves the burnt-in frame on screen rather than a
    // blank rectangle where the hearth was.
    this.interval = 1000 / this.fps
    this.sync()
  }

  // Fewer cells on a device that has told us it is small. Neither of these is
  // reliable (`deviceMemory` is Chromium-only and both are deliberately
  // coarse) so this is a hint, not a measurement, and the governor below is
  // what actually catches a machine that cannot keep up.
  get cellBudget() {
    const cores = navigator.hardwareConcurrency ?? 8
    const memory = navigator.deviceMemory ?? 8

    return cores <= 4 || memory <= 4
      ? this.constructor.LOW_END_CELL_BUDGET
      : this.constructor.CELL_BUDGET
  }

  // Character cells are measured rather than assumed, because the font size is
  // a clamp() on viewport width and the fallback face may not be the one we
  // asked for.
  measure() {
    // Start from whatever the stylesheet asks for, not from the size a
    // previous measure landed on. Otherwise resizing a window down and back
    // up ratchets the glyphs bigger and bigger.
    this.canvasTarget.style.fontSize = ""
    this.sparksTarget.style.fontSize = ""
    this.sizeGrid()

    // Over budget: scale the glyphs up by the square root of the overshoot
    // (cells go as area, so that is exactly the factor that lands on the budget)
    // and measure again against the size the browser actually applied.
    const budget = this.cellBudget
    if (this.cols * this.rows > budget) {
      const overshoot = Math.sqrt((this.cols * this.rows) / budget)
      const size = parseFloat(getComputedStyle(this.canvasTarget).fontSize) * overshoot
      // Both layers share one character grid, so their metrics have to stay
      // identical or the sparks drift off the fire they came out of.
      this.canvasTarget.style.fontSize = `${size}px`
      this.sparksTarget.style.fontSize = `${size}px`
      this.sizeGrid()
    }

    // rows × reach is how many rows a tongue should survive; multiplying by
    // the mean decay turns that into the heat it has to start with.
    // Uint8Array caps at 255.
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

    // A slow lateral draught. Pure symmetric randomness reads as static;
    // letting the whole fire lean one way and then the other is most of what
    // makes it look alive.
    const wind = Math.sin(now / 3400) * 0.8

    this.step(wind)
    this.stir()
    this.driftSparks(wind)

    this.render()
    this.renderSparks()

    this.govern(performance.now() - started)
  }

  // Drops the frame rate when the device cannot afford the one it has been
  // given. The cost is smoothed hard before it is believed: a single expensive
  // frame is usually something else on the page: a font landing, an image
  // decoding. Slowing the fire down because of it would be a permanent
  // answer to a temporary problem. It only ever steps down, because a fire
  // that speeds up and slows down again is more distracting than a slow one.
  govern(cost) {
    this.frameCost = this.frameCost ? this.frameCost * 0.9 + cost * 0.1 : cost

    const fallbacks = this.constructor.FALLBACK_FPS
    if (this.fallback >= fallbacks.length) return
    if (this.frameCost <= this.constructor.FRAME_BUDGET) return

    this.fps = fallbacks[this.fallback++]
    this.interval = 1000 / this.fps
    // Start the average again, so the next step down is judged on how the
    // device copes at the new rate rather than on how it coped at the old one.
    this.frameCost = 0
  }

  // --- Pointer interaction -----------------------------------------------

  // The pointer does two things: it shoves heat into the grid, so the flame
  // visibly leans toward the cursor, and it throws sparks off. Emission is
  // driven from the frame loop rather than from pointermove, because
  // pointermove fires at whatever rate the device feels like, so tying spark
  // count to it means a high-polling-rate mouse produces a firehose.
  stir() {
    if (!this.pointerInside) return

    const { cols, rows, heat, peak } = this
    const col = this.pointerCol
    const row = this.pointerRow

    // Only the fire responds. Gating on the flame's geometric reach rather
    // than on the heat under the cursor keeps this open-loop. Sampling heat
    // we ourselves injected last frame would let a puff sustain itself
    // anywhere on the page, including the empty sky above the fire where the
    // gradient is transparent and none of it would even be visible.
    if (row < rows * (1 - this.reachValue) - 2) return

    const speed = Math.hypot(col - (this.lastCol ?? col), row - (this.lastRow ?? row))
    const dx = col - (this.lastCol ?? col)
    this.lastCol = col
    this.lastRow = row

    // A small hot blob under the cursor. It rises and decays like any other
    // heat, so what you see is a puff of flame chasing the pointer.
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
      // Flung sideways by however fast the cursor was moving, so dragging
      // across the fire trails sparks behind rather than dropping them.
      vx: (Math.random() - 0.5) * 1.6 + drag * 0.3,
      vy: -(0.4 + Math.random() * 1.1),
      life,
      maxLife: life
    })
  }

  // A struck pop rather than a fountain: angles spread evenly over the upper
  // half of the circle so it reads as something knocked loose, not as more of
  // the fire's own updraught. Sideways speed is stretched because the grid's
  // cells are much taller than they are wide.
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
    // The gust test is `random() < |wind|`, pre-scaled to the 14-bit field it
    // is compared against below so the inner loop does no floating point.
    const gustOdds = Math.abs(wind) * 0x4000

    // The innermost loop on the page: it runs once per cell per frame, so
    // roughly a million times a second. Two things earn their keep here.
    //
    // The seed is a local rather than a field, so the whole random sequence
    // stays in a register for the duration and is written back once at the
    // end instead of a property store per cell.
    //
    // And one xorshift32 word answers all three questions a cell asks, taken
    // from disjoint bit fields: the low two bits are the decay (a uniform draw
    // over 0..3, which is where DECAY = 1.5 comes from), the next sixteen
    // scale to the sideways drift, and the top fourteen are the gust test.
    // Three `Math.random()` calls per cell was the single most expensive thing
    // in this file.
    let seed = this.seed

    // Top-down, reading row y and writing row y-1, so a row is always read
    // before this frame touches it. Iterating the other way lets heat travel
    // the full height in a single pass, so one random walk decides an
    // entire tongue, and the fire comes out as thin static threads instead of
    // something built up over frames.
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

  // Per-column intensity at the base of the fire.
  //
  // Re-rolling this every frame, the obvious thing, gives cold spots that
  // last one frame, which the flame above averages straight out into an even
  // sheet. Instead each column random-walks and is then smoothed against its
  // neighbours: the walk keeps injecting variation, the smoothing keeps it
  // low-frequency, and the equilibrium is broad hot and cold bands that drift
  // over seconds. Those bands are the tongues.
  //
  // Only `cols` wide rather than `cols × rows`, so this one stays on
  // `Math.random()`. The bit-slicing in `step` buys nothing at this size and
  // reads far worse.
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

  // Straight into the preallocated buffer: one table lookup and one store per
  // cell, no string built until the whole frame is ready. Building it a
  // character at a time instead means tens of thousands of intermediate
  // strings a second for the collector to deal with, which on a small device
  // shows up as periodic hitching rather than as a lower frame rate.
  render() {
    const { cols, rows, heat, frame, glyph } = this
    const stride = cols + 1

    for (let y = 0; y < rows; y++) {
      const row = y * cols
      const out = y * stride
      for (let x = 0; x < cols; x++) frame[out + x] = glyph[heat[row + x]]
    }

    // Minus one: the buffer carries a newline after every row including the
    // last, and a trailing blank line would push the grid up by a row.
    this.canvasTarget.textContent = this.decode(frame, rows * stride - 1)
  }

  // Sparks are sparse, so only the rows that actually hold one get built.
  // Every other row reuses one cached blank string, and a row that does hold
  // one is spliced out of that same blank rather than taken apart character by
  // character.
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
