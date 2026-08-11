import { Controller } from "@hotwired/stimulus"

// The hearth: a Doom-style fire, rendered as ASCII.
//
// The grid holds heat, not characters. Every frame each cell pulls from the
// cell below it, losing a little heat and drifting sideways, so heat rises and
// frays into tongues. Characters are the last step — heat indexes a density
// ramp — and colour is not in the markup at all: a CSS gradient sits behind
// the text and is clipped to it, so a character's colour follows its height up
// the flame. That means one textContent write per frame instead of thousands
// of coloured spans, which is what makes this cheap enough to leave running.
//
// Sparks are a second layer rather than more characters in the first, because
// the flame layer has no colour of its own — a spark drawn into it would be
// invisible the moment it rose past the point where the gradient runs out.
export default class extends Controller {
  static targets = ["canvas", "sparks"]
  static values = {
    fps: { type: Number, default: 24 },
    // How far up the frame the flame should climb, as a fraction of its
    // height. Peak heat is derived from this rather than fixed, because decay
    // is per *row* — a fixed peak makes the fire fill a short viewport and
    // look like a skyline in a tall one.
    // `.hearth__flames`'s gradient stops are placed against this number — the
    // ramp has to be spent by the time the flame dies or the top of the fire
    // renders as dark maroon noise. Move one, move the other.
    reach: { type: Number, default: 0.72 }
  }

  // Mean heat lost per row, i.e. the mean of `(Math.random() * 4) | 0`. Peak
  // heat is derived from it, so the two have to stay in step.
  static DECAY = 1.5

  // The low end is padded with blanks so cool cells drop out entirely. Without
  // that the whole flame stays lit and reads as a wall of text rather than as
  // fire with gaps between the tongues.
  //
  // Sparse at the tip, dense at the base. Mixed letterforms rather than a pure
  // symbol ramp — they read as embers rather than as a gradient swatch.
  static RAMP = "  ..':;i!ltfxXO0#%@"

  // Bright while young, faint as it dies.
  static SPARK_RAMP = "*+=:.'"

  // A ceiling, not a target. Without it a frantic mouse can grow the pool
  // without bound and every frame gets more expensive than the last.
  static MAX_SPARKS = 240

  // Sparks per click. Enough to read as a pop, small enough that a drum roll of
  // clicks cannot spend the whole budget before the first batch dies.
  static BURST = 20

  static SETTING_KEY = "keep:hearth"

  connect() {
    this.reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.onResize = this.debounce(() => this.reset(), 150)
    window.addEventListener("resize", this.onResize)
    window.addEventListener("keep:settings-changed", this.onSettingsChanged)
    this.element.addEventListener("pointermove", this.onPointerMove)
    this.element.addEventListener("pointerleave", this.onPointerLeave)
    this.element.addEventListener("click", this.onClick)
    this.reset()
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    window.removeEventListener("keep:settings-changed", this.onSettingsChanged)
    this.element.removeEventListener("pointermove", this.onPointerMove)
    this.element.removeEventListener("pointerleave", this.onPointerLeave)
    this.element.removeEventListener("click", this.onClick)
    cancelAnimationFrame(this.handle)
    clearTimeout(this.resizeTimer)
  }

  // The system preference wins outright; the in-page toggle can only turn the
  // fire off on top of it, never force motion on someone who asked for none.
  get animated() {
    if (this.reducedMotion.matches) return false

    try {
      return window.localStorage.getItem(this.constructor.SETTING_KEY) !== "off"
    } catch {
      return true
    }
  }

  onSettingsChanged = () => this.reset()

  // --- Pointer -----------------------------------------------------------

  onPointerMove = (event) => {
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
    // sparks — and someone who asked for no motion did not ask for this.
    if (!this.animated) return
    // Nothing guards the menu panels or the toasts: both are fixed to the
    // viewport from the layout, so they are not descendants of this section and
    // a click on one never reaches this listener in the first place.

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
    this.measure()
    this.heat = new Uint8Array(this.cols * this.rows)
    this.source = new Float32Array(this.cols).fill(1)
    this.scratch = new Float32Array(this.cols)
    this.sparks = []
    this.blankLine = " ".repeat(this.cols)
    this.sparksDrawn = false
    // The grid just changed size, so the last cursor position is in the old
    // coordinate space and would read as a jump.
    this.lastCol = null
    this.lastRow = null

    // Heat climbs one row per step, so from a cold grid the fire takes a row's
    // worth of frames to reach full height — several seconds of a hero that
    // looks broken. Burn it in synchronously instead; it is one pass of a few
    // million integer ops and it only happens on connect and on resize.
    for (let i = 0; i < this.rows + 40; i++) this.step()
    this.render()

    // Still a fire, just not a moving one — turning the animation off in the
    // front gate's settings leaves the burnt-in frame on screen rather than a
    // blank rectangle where the hearth was.
    if (!this.animated) return

    this.interval = 1000 / this.fpsValue
    this.lastFrame = 0
    this.handle = requestAnimationFrame(this.tick)
  }

  // Character cells are measured rather than assumed, because the font size is
  // a clamp() on viewport width and the fallback face may not be the one we
  // asked for.
  measure() {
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

    // rows × reach is how many rows a tongue should survive; multiplying by
    // the mean decay turns that into the heat it has to start with.
    // Uint8Array caps at 255.
    const climb = this.rows * this.reachValue * this.constructor.DECAY
    this.peak = Math.min(255, Math.max(12, Math.round(climb)))
  }

  // --- Simulation --------------------------------------------------------

  tick = (now) => {
    this.handle = requestAnimationFrame(this.tick)
    if (now - this.lastFrame < this.interval) return
    this.lastFrame = now

    // A slow lateral draught. Pure symmetric randomness reads as static;
    // letting the whole fire lean one way and then the other is most of what
    // makes it look alive.
    const wind = Math.sin(now / 3400) * 0.8

    this.step(wind)
    this.stir()
    this.driftSparks(wind)

    this.render()
    this.renderSparks()
  }

  // --- Pointer interaction -----------------------------------------------

  // The pointer does two things: it shoves heat into the grid, so the flame
  // visibly leans toward the cursor, and it throws sparks off. Emission is
  // driven from the frame loop rather than from pointermove, because
  // pointermove fires at whatever rate the device feels like — tying spark
  // count to it means a high-polling-rate mouse produces a firehose.
  stir() {
    if (!this.pointerInside) return

    const { cols, rows, heat, peak } = this
    const col = this.pointerCol
    const row = this.pointerRow

    // Only the fire responds. Gating on the flame's geometric reach rather
    // than on the heat under the cursor keeps this open-loop — sampling heat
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
    for (let y = cy - 1; y <= cy + 1; y++) {
      if (y < 0 || y >= rows) continue
      for (let x = cx - 2; x <= cx + 2; x++) {
        if (x < 0 || x >= cols) continue
        const index = y * cols + x
        heat[index] = Math.min(255, Math.max(heat[index], (peak * 0.75) | 0))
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
    const leanChance = Math.abs(wind)

    // Top-down, reading row y and writing row y-1, so a row is always read
    // before this frame touches it. Iterating the other way lets heat travel
    // the full height in a single pass — one random walk then decides an
    // entire tongue, and the fire comes out as thin static threads instead of
    // something built up over frames.
    for (let y = 1; y < rows; y++) {
      for (let x = 0; x < cols; x++) {
        const drift = ((Math.random() * 3) | 0) - 1
        const gust = Math.random() < leanChance ? lean : 0
        const targetX = x + drift + gust
        if (targetX < 0 || targetX >= cols) continue

        const decay = (Math.random() * 4) | 0
        heat[(y - 1) * cols + targetX] = Math.max(0, heat[y * cols + x] - decay)
      }
    }
  }

  // Per-column intensity at the base of the fire.
  //
  // Re-rolling this every frame — the obvious thing — gives cold spots that
  // last one frame, which the flame above averages straight out into an even
  // sheet. Instead each column random-walks and is then smoothed against its
  // neighbours: the walk keeps injecting variation, the smoothing keeps it
  // low-frequency, and the equilibrium is broad hot and cold bands that drift
  // over seconds. Those bands are the tongues.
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

  render() {
    const { cols, rows, heat, peak } = this
    const ramp = this.constructor.RAMP
    const scale = ramp.length / (peak + 1)
    const lines = new Array(rows)

    for (let y = 0; y < rows; y++) {
      let line = ""
      const row = y * cols
      for (let x = 0; x < cols; x++) line += ramp[(heat[row + x] * scale) | 0]
      lines[y] = line
    }

    this.canvasTarget.textContent = lines.join("\n")
  }

  // Sparks are sparse, so only the rows that actually hold one get built —
  // every other row reuses one cached blank string.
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
      const chars = blankLine.split("")
      for (const [ x, char ] of hits) chars[x] = char
      lines[y] = chars.join("")
    }

    this.sparksTarget.textContent = lines.join("\n")
    this.sparksDrawn = true
  }

  // --- Utilities ---------------------------------------------------------

  debounce(fn, wait) {
    return () => {
      clearTimeout(this.resizeTimer)
      this.resizeTimer = setTimeout(fn, wait)
    }
  }
}
