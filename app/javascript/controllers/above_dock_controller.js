import { Controller } from "@hotwired/stimulus"

// A sticky panel's max-height in CSS only fits once it has stuck; before that it starts lower and runs under the dock.
export default class extends Controller {
  static GAP = 12

  connect() {
    this.queue = () => {
      cancelAnimationFrame(this.frame)
      this.frame = requestAnimationFrame(() => this.fit())
    }
    window.addEventListener("scroll", this.queue, { passive: true })
    window.addEventListener("resize", this.queue)
    this.fit()
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    window.removeEventListener("scroll", this.queue)
    window.removeEventListener("resize", this.queue)
    this.element.style.removeProperty("max-height")
  }

  fit() {
    if (getComputedStyle(this.element).position !== "sticky") {
      this.element.style.removeProperty("max-height")
      return
    }

    const dock = document.querySelector(".dock")?.getBoundingClientRect()
    const floor = dock?.height ? dock.top : window.innerHeight
    const room = floor - this.element.getBoundingClientRect().top - this.constructor.GAP
    this.element.style.maxHeight = `${Math.max(room, 240)}px`
  }
}
