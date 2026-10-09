import { Controller } from "@hotwired/stimulus"

// Hover and focus show the bubble in CSS; this keeps it open after a tap or click.
export default class extends Controller {
  static OPEN = "is-open"

  connect() {
    this.outside = (event) => { if (!this.element.contains(event.target)) this.close() }
    this.escape = (event) => { if (event.key === "Escape") this.close() }
  }

  disconnect() {
    this.close()
  }

  toggle(event) {
    event.preventDefault()
    this.element.classList.contains(this.constructor.OPEN) ? this.close() : this.open()
  }

  open() {
    this.element.classList.add(this.constructor.OPEN)
    document.addEventListener("pointerdown", this.outside)
    document.addEventListener("keydown", this.escape)
  }

  close() {
    this.element.classList.remove(this.constructor.OPEN)
    document.removeEventListener("pointerdown", this.outside)
    document.removeEventListener("keydown", this.escape)
  }
}
