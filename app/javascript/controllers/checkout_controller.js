import { Controller } from "@hotwired/stimulus"

// The confirmation between the Purchase button and the money, three steps:
// the note, the terms, and the region. The form's real submit lives on the
// last one, next to the note field and the terms the buyer has to tick, so
// there is no way to place an order without having had all three on screen.
//
// The dialog only becomes a modal when it opens: `open` writes
// `data-controller="modal"` onto it and Stimulus connects the controller that
// seals the page behind it. Wiring it up front would seal the page on load.
// The steps are stacked and all visible until that same moment, so a browser
// without scripts (see `connect`) shows every field at once rather than
// getting stuck on step one.
export default class extends Controller {
  static targets = ["dialog", "step"]

  // The gate ships inline so a browser without scripts can still order (a
  // scripting media query is holding it off screen by the time we run).
  // From here on it is a modal: hidden until Purchase, dialog semantics on,
  // because a static section calling itself a modal would be lying to a
  // screen reader. The steps become a stepper here too, for the same reason:
  // wiring that up front would leave steps two and three unreachable without
  // JavaScript to advance past them.
  connect() {
    this.dialogTarget.hidden = true
    this.dialogTarget.classList.remove("gate--inline")
    this.dialogTarget.setAttribute("role", "dialog")
    this.dialogTarget.setAttribute("aria-modal", "true")
    this.step = 0
    this.showStep()
  }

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
    this.step = 0
    this.showStep()
  }

  close() {
    this.dialogTarget.removeAttribute("data-controller")
    this.dialogTarget.hidden = true
  }

  // Validated here rather than left to the final submit, because the
  // checkbox's step is hidden by then, and a browser skips validating a
  // field it is not rendering.
  next() {
    const field = this.stepTargets[this.step].querySelector("input, textarea")
    if (field && !field.reportValidity()) return

    this.step = Math.min(this.step + 1, this.stepTargets.length - 1)
    this.showStep()
  }

  back() {
    this.step = Math.max(this.step - 1, 0)
    this.showStep()
  }

  showStep() {
    this.stepTargets.forEach((step, i) => { step.hidden = i !== this.step })
  }
}
