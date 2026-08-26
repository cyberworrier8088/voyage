import { Controller } from "@hotwired/stimulus"

// The confirmation between the Purchase button and the money. The form's real
// submit lives inside the dialog, next to the note field and the terms the
// buyer has to tick, so there is no way to place an order without having had
// them on screen.
//
// The dialog only becomes a modal when it opens: `open` writes
// `data-controller="modal"` onto it and Stimulus connects the controller that
// seals the page behind it. Wiring it up front would seal the page on load.
export default class extends Controller {
  static targets = ["dialog"]

  // Also the catch for implicit submission: Enter in the quantity field
  // submits the form, and that submit has to land in the dialog rather than
  // past it.
  guard(event) {
    if (this.dialogTarget.hidden) {
      event.preventDefault()
      this.open()
    }
  }

  open() {
    // Only the fields outside the dialog: the required checkbox inside it is
    // still hidden, and asking the browser to report on a field it cannot
    // focus reports nothing.
    const qty = this.element.querySelector("#quantity")
    if (qty && !qty.reportValidity()) return

    this.dialogTarget.hidden = false
    this.dialogTarget.setAttribute("data-controller", "modal")
  }

  close() {
    this.dialogTarget.removeAttribute("data-controller")
    this.dialogTarget.hidden = true
  }
}
