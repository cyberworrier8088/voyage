import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["glow"]

  connect() {
    this.fine = matchMedia("(hover: hover) and (pointer: fine)").matches
  }

  move(event) {
    if (!this.fine) return
    const box = this.element.getBoundingClientRect()
    this.glowTarget.style.setProperty("--x", `${event.clientX - box.left}px`)
    this.glowTarget.style.setProperty("--y", `${event.clientY - box.top}px`)
    this.element.classList.add("is-lit")
  }

  leave() {
    this.element.classList.remove("is-lit")
  }
}
