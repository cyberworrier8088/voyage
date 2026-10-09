import { Controller } from "@hotwired/stimulus"

// Lives on the <dialog> itself. Focus trapping, Escape and focus return are native to showModal().
export default class extends Controller {
  static values = { open: Boolean, inline: Boolean }

  connect() {
    // Rendered open and in-flow for visitors without JavaScript.
    if (this.inlineValue) {
      this.element.close()
      this.element.classList.remove("gate--inline")
    }
    if (this.openValue) this.element.showModal()
    // Turbo snapshots the page before disconnect() runs; an open dialog in the
    // snapshot would come back as a plain in-flow block.
    document.addEventListener("turbo:before-cache", this.close)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.close)
  }

  close = () => this.element.close()

  // The dialog element is the full-screen dim layer, so a press on it and not on the panel is outside.
  // Checked on pointerdown so a drag-select that ends past the panel's edge doesn't close a form.
  backdrop(event) {
    if (event.target === this.element) this.element.close()
  }
}
