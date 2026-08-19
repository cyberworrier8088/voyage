import { Controller } from "@hotwired/stimulus"

// Narrows a submission's history to the ships, the devlogs and the verdicts.
//
// Client side on purpose: the entries are already on the page, and a reviewer
// skimming a long history for what the participant actually did should not be
// waiting on a request to hide an edit.
//
// The kinds to keep come from the component rather than being restated here,
// so adding one is one change and not two.
export default class extends Controller {
  static targets = ["entry", "toggle"]
  static values = { keep: Array }

  // The tick is on when the page arrives, so the first filter runs here rather
  // than waiting for somebody to touch it.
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
