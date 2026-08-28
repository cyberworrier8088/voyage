import { Controller } from "@hotwired/stimulus"

// Three-step purchase confirmation (note, terms, region); the real submit
// is on the last step so an order can't be placed without all three shown.
//
// `open` wires `data-controller="modal"` onto the dialog rather than at
// connect time, so a page without JS never gets sealed behind a modal it
// can't dismiss; until then all steps render stacked and visible.
export default class extends Controller {
  static targets = ["dialog", "step"]

  // Ships inline (visible, no modal semantics) for no-JS browsers; a
  // scripting media query hides it once JS is confirmed present. From here
  // it becomes the real modal/stepper.
  connect() {
    this.dialogTarget.hidden = true
    this.dialogTarget.classList.remove("gate--inline")
    this.dialogTarget.setAttribute("role", "dialog")
    this.dialogTarget.setAttribute("aria-modal", "true")
    this.step = 0
    this.showStep()
  }

  // Catches Enter in the quantity field, which would otherwise submit past
  // the dialog.
  guard(event) {
    if (this.dialogTarget.hidden) {
      event.preventDefault()
      this.open()
    }
  }

  open() {
    // Only checks fields outside the dialog — reportValidity() on a hidden
    // field (the dialog's checkbox) reports nothing.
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

  // Validated per-step since a browser skips validating hidden fields, so
  // the final submit alone wouldn't catch an earlier step's checkbox.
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
