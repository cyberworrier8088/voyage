import { Controller } from "@hotwired/stimulus"

// Narrows a submission's history to ships, devlogs, and verdicts.
// Client-side: entries are already on the page, no need for a round trip.
// Kinds to keep come from the component (data-*-keep-value), not restated here.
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
