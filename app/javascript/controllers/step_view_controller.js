import { Controller } from "@hotwired/stimulus"

// A trail stop or step row click expands that step inside the region panel's step list. The back
// button and Escape collapse the open step first, and only then leave the region.
export default class extends Controller {
  static targets = ["step", "reward"]
  static classes = ["open"]

  show(event) {
    const { region, index } = event.detail
    if (region !== this.element.dataset.region) return

    this.open(String(index))
  }

  toggle(event) {
    const step = event.currentTarget.closest("[data-step-view-target~='step']")
    step.classList.contains(this.openClass) ? this.reset() : this.open(step.dataset.index.split(" ")[0])
  }

  open(index) {
    let shown
    this.stepTargets.forEach((step) => {
      const match = step.dataset.index.split(" ").includes(index)
      step.classList.toggle(this.openClass, match)
      step.querySelector("button[aria-expanded]")?.setAttribute("aria-expanded", String(match))
      if (match) shown = step
    })
    shown?.querySelector(".campaign-steps__row")?.focus({ preventScroll: true })
    shown?.scrollIntoView({ block: "nearest" })
    if (index === "finish") this.flashReward()
  }

  flashReward() {
    if (!this.hasRewardTarget) return
    const card = this.rewardTarget
    card.scrollIntoView({ block: "nearest" })
    card.classList.remove("is-flashing")
    void card.offsetWidth
    card.classList.add("is-flashing")
  }

  back(event) {
    if (!this.isOpen) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.reset()
    this.dispatch("back")
  }

  reset() {
    this.stepTargets.forEach((step) => {
      step.classList.remove(this.openClass)
      step.querySelector("button[aria-expanded]")?.setAttribute("aria-expanded", "false")
    })
  }

  get isOpen() {
    return !this.element.hidden && this.stepTargets.some((step) => step.classList.contains(this.openClass))
  }
}
