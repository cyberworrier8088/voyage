import { Controller } from "@hotwired/stimulus"

// A trail stop click expands its step inside the region panel's step list. The back button and
// Escape collapse the open step first, and only then leave the region.
export default class extends Controller {
  static targets = ["step", "detail"]
  static classes = ["open"]

  show(event) {
    const { region, index } = event.detail
    if (region !== this.element.dataset.region) return

    this.stepTargets.forEach((step) => {
      step.classList.toggle(this.openClass, step.dataset.index === index)
    })
    this.detailTargets.forEach((detail) => {
      detail.hidden = detail.closest("[data-index]").dataset.index !== index
    })
    const shown = this.stepTargets.find((step) => step.dataset.index === index)
    shown?.focus({ preventScroll: true })
    shown?.scrollIntoView({ block: "nearest" })
  }

  back(event) {
    if (!this.open) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.reset()
    this.dispatch("back")
  }

  reset() {
    this.stepTargets.forEach((step) => step.classList.remove(this.openClass))
    this.detailTargets.forEach((detail) => { detail.hidden = true })
  }

  get open() {
    return !this.element.hidden && this.detailTargets.some((detail) => !detail.hidden)
  }
}
