import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["entry", "toggle"]
  static values = { keep: Array }

  connect() {
    this.filter()
  }

  filter() {
    const only = this.toggleTarget.checked

    this.entryTargets.forEach((entry) => {
      entry.hidden = only && !this.keepValue.includes(entry.dataset.kind)
    })
  }
}
