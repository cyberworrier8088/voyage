import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "error", "step", "steps", "mark"]

  // A page without JS never gets sealed behind a modal it can't dismiss: this element starts visible.
  connect() {
    this.dialogTarget.hidden = true
    this.dialogTarget.classList.remove("gate--inline")
    this.dialogTarget.setAttribute("role", "dialog")
    this.dialogTarget.setAttribute("aria-modal", "true")
    this.step = 0
    this.showStep()
  }

  // Catches Enter in the quantity field, which would otherwise submit past the dialog.
  guard(event) {
    if (this.dialogTarget.hidden) {
      event.preventDefault()
      this.open()
    }
  }

  open() {
    const fields = this.element.querySelectorAll("#quantity, [name='option_value_ids[]']")
    for (const field of fields) if (!field.reportValidity()) return

    this.dialogTarget.hidden = false
    this.dialogTarget.setAttribute("data-controller", "modal")
    this.step = 0
    this.showStep()
  }

  close() {
    this.dialogTarget.removeAttribute("data-controller")
    this.dialogTarget.hidden = true
    this.errorTarget.replaceChildren()
  }

  // Validated per-step since a browser skips validating hidden fields; the final submit alone wouldn't catch it.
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
    this.markTargets.forEach((mark, i) => mark.classList.toggle("is-on", i <= this.step))
    if (this.hasStepsTarget) {
      this.stepsTarget.setAttribute("aria-label", `Step ${this.step + 1} of ${this.stepTargets.length}`)
    }
  }
}
