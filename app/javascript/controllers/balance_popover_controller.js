import { Controller } from "@hotwired/stimulus"

const FOCUSABLE = "a, button, input, select, textarea, [tabindex]"

export default class extends Controller {
  static targets = ["button", "panel"]

  connect() {
    this.outside = (event) => {
      if (this.element.contains(event.target)) return

      this.close()
      if (!event.target.closest(FOCUSABLE)) this.buttonTarget.focus({ preventScroll: true })
    }
    this.focusout = (event) => {
      // A click on the panel's plain text blurs with no relatedTarget; pointerdown handles clicks.
      if (!event.relatedTarget || this.element.contains(event.relatedTarget)) return

      this.close()
    }
    // Turbo can cache the page with the popover open.
    this.close()
  }

  disconnect() {
    this.close()
  }

  toggle() {
    this.panelTarget.hidden ? this.open() : this.close()
  }

  escape() {
    if (this.panelTarget.hidden) return

    this.close()
    this.buttonTarget.focus()
  }

  open() {
    this.panelTarget.hidden = false
    this.buttonTarget.setAttribute("aria-expanded", "true")
    document.addEventListener("pointerdown", this.outside)
    this.element.addEventListener("focusout", this.focusout)
  }

  close() {
    this.panelTarget.hidden = true
    this.buttonTarget.setAttribute("aria-expanded", "false")
    document.removeEventListener("pointerdown", this.outside)
    this.element.removeEventListener("focusout", this.focusout)
  }
}
