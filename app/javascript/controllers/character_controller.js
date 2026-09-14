import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["step"]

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
