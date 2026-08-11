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
export default class extends Controller {
  static targets = ["canvas"]
  static values = {
    fps: { type: Number, default: 24 },
    // How far up the frame the flame should climb, as a fraction of its
    // height. Peak heat is derived from this rather than fixed, because decay
    // is per *row* — a fixed peak makes the fire fill a short viewport and
    // look like a skyline in a tall one.
    reach: { type: Number, default: 0.5 }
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

  connect() {
    this.reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.onResize = this.debounce(() => this.reset(), 150)
    window.addEventListener("resize", this.onResize)
    this.reset()
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
    cancelAnimationFrame(this.handle)
    clearTimeout(this.resizeTimer)
  }

  // --- Setup -------------------------------------------------------------

  reset() {
    cancelAnimationFrame(this.handle)
    this.measure()
    this.heat = new Uint8Array(this.cols * this.rows)
    this.source = new Float32Array(this.cols).fill(1)
    this.scratch = new Float32Array(this.cols)

    // Heat climbs one row per step, so from a cold grid the fire takes a row's
    // worth of frames to reach full height — several seconds of a hero that
    // looks broken. Burn it in synchronously instead; it is one pass of a few
    // million integer ops and it only happens on connect and on resize.
    for (let i = 0; i < this.rows + 40; i++) this.step()
    this.render()

    // Still a fire, just not a moving one.
    if (this.reducedMotion.matches) return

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
    const charWidth = probe.getBoundingClientRect().width / 100
    probe.remove()

    const lineHeight = parseFloat(getComputedStyle(this.canvasTarget).lineHeight)
    const box = this.element.getBoundingClientRect()

    this.cols = Math.max(24, Math.ceil(box.width / charWidth) + 1)
    this.rows = Math.max(16, Math.ceil(box.height / lineHeight) + 1)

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
    this.step(Math.sin(now / 3400) * 0.8)
    this.render()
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

  // --- Utilities ---------------------------------------------------------

  debounce(fn, wait) {
    return () => {
      clearTimeout(this.resizeTimer)
      this.resizeTimer = setTimeout(fn, wait)
    }
  }
}
