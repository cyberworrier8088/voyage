import { Controller } from "@hotwired/stimulus"

// Animates the map from the full view to the selected region's zoom frame.
// The markup ships with the zoomed viewBox, so no-JS and reduced-motion
// users land directly on the final frame.
export default class extends Controller {
  static values = { from: String, duration: { type: Number, default: 600 } }

  connect() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    const from = this.fromValue.split(" ").map(Number)
    const to = this.element.getAttribute("viewBox").split(" ").map(Number)
    if (from.length !== 4 || from.some(isNaN) || to.some(isNaN)) return

    const start = performance.now()
    const easeOut = t => 1 - Math.pow(1 - t, 3)
    const tick = now => {
      const t = Math.min((now - start) / this.durationValue, 1)
      const box = from.map((f, i) => f + (to[i] - f) * easeOut(t))
      this.element.setAttribute("viewBox", box.join(" "))
      if (t < 1) this.frame = requestAnimationFrame(tick)
    }
    this.frame = requestAnimationFrame(tick)
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
  }
}
