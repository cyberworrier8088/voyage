import { Controller } from "@hotwired/stimulus"

// Opens and closes a `.gate` panel on demand. `data-controller="modal"` is
// attached only while open, so the page isn't sealed behind a hidden dialog.
export default class extends Controller {
  static targets = ["panel"]

  open() {
    this.opener = document.activeElement
    this.panelTarget.hidden = false
    this.panelTarget.setAttribute("role", "dialog")
    this.panelTarget.setAttribute("aria-modal", "true")
    this.panelTarget.setAttribute("data-controller", "modal")
  }

  // Hiding the panel drops focus to <body> before the modal controller
  // disconnects, so its own focus return never fires; hand it back here.
  close() {
    this.panelTarget.removeAttribute("data-controller")
    this.panelTarget.hidden = true
    this.opener?.focus?.()
  }
}
