import { Controller } from "@hotwired/stimulus"

// Animates the map from the full view to the selected region's zoom frame.
// The markup ships with the wide viewBox, so no-JS and reduced-motion users
// land directly on that frame. Narrow screens get their own frame
// (`narrow`), swapped in before the first paint and on rotation. Every drawn
// frame is announced as `map-zoom:frame` so the trail overlay can follow.
export default class extends Controller {
  static values = { from: String, narrow: String, duration: { type: Number, default: 600 } }

  connect() {
    this.wide = this.parse(this.element.getAttribute("viewBox"))
    this.narrowQuery = window.matchMedia("(max-width: 40rem)")
    this.onQueryChange = () => {
      cancelAnimationFrame(this.frame)
      this.draw(this.target())
    }
    this.narrowQuery.addEventListener("change", this.onQueryChange)

    const from = this.parse(this.fromValue)
    const to = this.target()
    if (!from || !to) return

    // No zoom-in on a narrow screen: the stage is reshaped to the frame, and
    // animating between two aspect ratios would letterbox mid-flight.
    if (this.narrowQuery.matches || window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      this.draw(to)
      return
    }

    this.draw(from)
    const start = performance.now()
    const easeOut = t => 1 - Math.pow(1 - t, 3)
    const tick = now => {
      const t = Math.min((now - start) / this.durationValue, 1)
      this.draw(from.map((f, i) => f + (to[i] - f) * easeOut(t)))
      if (t < 1) this.frame = requestAnimationFrame(tick)
    }
    this.frame = requestAnimationFrame(tick)
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    this.narrowQuery.removeEventListener("change", this.onQueryChange)
  }

  target() {
    const narrow = this.hasNarrowValue && this.parse(this.narrowValue)
    return this.narrowQuery.matches && narrow ? narrow : this.wide
  }

  // The stage takes the frame's shape so the overlay's percent positions
  // map straight onto the drawing with no letterboxing.
  draw(viewBox) {
    this.element.setAttribute("viewBox", viewBox.join(" "))
    const stage = this.element.closest(".map-stage")
    if (stage) stage.style.aspectRatio = `${viewBox[2]} / ${viewBox[3]}`
    this.dispatch("frame", { detail: { viewBox } })
  }

  parse(text) {
    const box = (text || "").split(" ").map(Number)
    return box.length === 4 && !box.some(isNaN) ? box : null
  }
}
