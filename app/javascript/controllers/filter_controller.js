import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["tab", "row", "empty"]

  select(event) {
    const wanted = event.currentTarget.dataset.filter

    this.tabTargets.forEach((tab) => {
      const current = tab.dataset.filter === wanted
      tab.classList.toggle("is-current", current)
      tab.setAttribute("aria-pressed", current)
    })

    let shown = 0
    this.rowTargets.forEach((row) => {
      const match = wanted === "all" || row.dataset.status === wanted
      row.hidden = !match
      if (match) shown += 1
    })

    if (this.hasEmptyTarget) this.emptyTarget.hidden = shown > 0
  }
}
