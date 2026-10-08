import { Controller } from "@hotwired/stimulus"

// The journal is its own Stimulus controller next to this bar, so the bar talks to it through window events.
export default class extends Controller {
  static targets = ["tab"]
  static values = { open: Boolean }

  map() {
    this.dispatch("map")
  }

  journal() {
    this.dispatch("journal")
  }

  sync(event) {
    this.openValue = event.detail.open
  }

  openValueChanged() {
    this.tabTargets.forEach((tab) => {
      const current = (tab.dataset.page === "journal") === this.openValue
      tab.setAttribute("aria-selected", current)
    })
  }
}
