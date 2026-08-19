import { Controller } from "@hotwired/stimulus"

// The dropdown at the bottom of the Reviews panel. A reviewer picks what they
// are about to leave and the matching form appears under it.
//
// Each pane is its own <form> with its own action, rather than one form that
// rewrites its own action and field names. A hidden pane's fields belong to a
// form that is not being submitted, so nothing has to be cleared or disabled to
// keep a comment out of an approval.
//
// Approving and rejecting share one pane and differ only in the hidden verdict
// and the submit button, both of which this sets.
export default class extends Controller {
  static targets = ["kind", "pane", "verdict", "button", "hours"]

  connect() {
    this.show()
  }

  show() {
    const kind = this.kindTarget.value
    const decision = kind === "approve" || kind === "reject"
    const pane = decision ? "decision" : kind

    this.paneTargets.forEach((element) => {
      element.hidden = element.dataset.kind !== pane
    })

    if (!decision) return

    if (this.hasVerdictTarget) this.verdictTarget.value = kind
    this.buttonTargets.forEach((element) => {
      element.hidden = element.dataset.verdict !== kind
    })
    // Hours belong to an approval only.
    this.hoursTargets.forEach((element) => {
      element.hidden = kind !== "approve"
    })
  }
}
