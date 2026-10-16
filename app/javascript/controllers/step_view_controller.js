import { Controller } from "@hotwired/stimulus"

// A region panel shows either the campaign summary or one step's detail. The back button and
// Escape return to the summary first, and only then leave the region.
export default class extends Controller {
  static targets = ["summary", "step", "scroll"]

  show(event) {
    const { region, index } = event.detail
    if (region !== this.element.dataset.region) return

    this.summaryTarget.hidden = true
    this.stepTargets.forEach((step) => { step.hidden = step.dataset.index !== index })
    this.scrollTarget.scrollTop = 0
    const shown = this.stepTargets.find((step) => !step.hidden)
    shown?.focus({ preventScroll: true })
    if (window.matchMedia("(width < 64rem)").matches) shown?.scrollIntoView({ block: "nearest" })
  }

  back(event) {
    if (!this.open) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.reset()
    this.dispatch("back")
  }

  reset() {
    this.stepTargets.forEach((step) => { step.hidden = true })
    this.summaryTarget.hidden = false
  }

  get open() {
    return !this.element.hidden && this.stepTargets.some((step) => !step.hidden)
  }
}
