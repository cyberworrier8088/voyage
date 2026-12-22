import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.viewport = window.visualViewport
    if (!this.viewport) return

    this.queue = () => {
      cancelAnimationFrame(this.frame)
      this.frame = requestAnimationFrame(() => this.fit())
    }
    this.viewport.addEventListener("resize", this.queue)
    this.viewport.addEventListener("scroll", this.queue)
    this.element.addEventListener("focusin", this.queue)
    this.element.addEventListener("focusout", this.queue)
    this.fit()
  }

  disconnect() {
    if (!this.viewport) return

    cancelAnimationFrame(this.frame)
    this.viewport.removeEventListener("resize", this.queue)
    this.viewport.removeEventListener("scroll", this.queue)
    this.element.removeEventListener("focusin", this.queue)
    this.element.removeEventListener("focusout", this.queue)
    this.element.removeAttribute("data-keyboard-open")
    this.element.style.removeProperty("--keyboard-inset")
  }

  fit() {
    const field = document.activeElement
    const editing = this.element.contains(field) &&
      field.matches("textarea, input:not([type=hidden]):not([type=checkbox]):not([type=radio]):not([type=file])")
    const open = editing && this.viewport.scale === 1 && window.innerHeight - this.viewport.height > 120
    this.element.toggleAttribute("data-keyboard-open", open)
    if (open) {
      const inset = Math.max(0, window.innerHeight - this.viewport.height - this.viewport.offsetTop)
      this.element.style.setProperty("--keyboard-inset", `${inset}px`)
    } else {
      this.element.style.removeProperty("--keyboard-inset")
    }
  }
}
