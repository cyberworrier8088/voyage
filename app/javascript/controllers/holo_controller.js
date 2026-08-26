import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"

// Holo effect for gemmed cards. CSS handles visuals; this tracks pointer to set --px/--py/--rx/--ry/--holo.
export default class extends Controller {
  static values = { tilt: { type: Number, default: 7 } }

  connect() {
    this.rest()
  }

  disconnect() {
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  move(event) {
    if (!enabled(SETTINGS.transitions)) return

    const box = this.element.getBoundingClientRect()
    const x = (event.clientX - box.left) / box.width
    const y = (event.clientY - box.top) / box.height

    if (this.frame) cancelAnimationFrame(this.frame)
    this.frame = requestAnimationFrame(() => this.#paint(x, y))
  }

  rest() {
    if (this.frame) cancelAnimationFrame(this.frame)
    this.frame = null
    this.#set({ px: 50, py: 50, rx: 0, ry: 0, holo: 0 })
  }

  #paint(x, y) {
    this.#set({
      px: (x * 100).toFixed(2),
      py: (y * 100).toFixed(2),
      rx: ((0.5 - y) * this.tiltValue * 2).toFixed(2),
      ry: ((x - 0.5) * this.tiltValue * 2).toFixed(2),
      holo: 1
    })
  }

  #set({ px, py, rx, ry, holo }) {
    const style = this.element.style
    style.setProperty("--px", `${px}%`)
    style.setProperty("--py", `${py}%`)
    style.setProperty("--rx", `${rx}deg`)
    style.setProperty("--ry", `${ry}deg`)
    style.setProperty("--holo", holo)
  }
}
