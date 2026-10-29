import { Controller } from "@hotwired/stimulus"

// A trail stop or tree node click expands its step inside the region panel's step list. The back
// button and Escape collapse the open step first, and only then leave the region.
export default class extends Controller {
  static targets = ["step", "detail", "pick"]
  static classes = ["open"]

  show(event) {
    const { region, index } = event.detail
    if (region !== this.element.dataset.region) return

    this.open(index)
  }

  pick(event) {
    this.open(event.currentTarget.dataset.index)
  }

  open(index) {
    this.stepTargets.forEach((step) => {
      step.classList.toggle(this.openClass, step.dataset.index === index)
    })
    this.detailTargets.forEach((detail) => {
      detail.hidden = detail.closest("[data-index]").dataset.index !== index
    })
    this.pickTargets.forEach((node) => node.setAttribute("aria-pressed", String(node.dataset.index === index)))
    const shown = this.stepTargets.find((step) => step.dataset.index === index)
    shown?.focus({ preventScroll: true })
    shown?.scrollIntoView({ block: "nearest" })
  }

  back(event) {
    if (!this.isOpen) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.reset()
    this.dispatch("back")
  }

  reset() {
    this.stepTargets.forEach((step) => step.classList.remove(this.openClass))
    this.detailTargets.forEach((detail) => { detail.hidden = true })
    this.pickTargets.forEach((node) => node.setAttribute("aria-pressed", "false"))
  }

  get isOpen() {
    return !this.element.hidden && this.stepTargets.some((step) => step.classList.contains(this.openClass))
  }
}
