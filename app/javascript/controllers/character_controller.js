import { Controller } from "@hotwired/stimulus"

// Splits the character form (name, then class) into one screen at a time.
// Ships with both steps visible for no-JS browsers; connect() hides step 2
// until step 1 validates.
export default class extends Controller {
  static targets = ["step"]

  // Jumps to step 2 on reconnect if step 1 already has a value (e.g. the
  // class choice failed validation and the page re-rendered) so the error
  // is visible without the visitor re-navigating there.
  connect() {
    const firstField = this.stepTargets[0].querySelector("input, select")
    this.step = firstField && firstField.value ? 1 : 0
    this.showStep()
  }

  next() {
    const field = this.stepTargets[this.step].querySelector("input, select")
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
