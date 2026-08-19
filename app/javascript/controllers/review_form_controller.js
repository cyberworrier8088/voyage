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
  static targets = ["kind", "pane", "verdict", "button", "hours", "hoursFields"]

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
    // Hours belong to an approval only, and the fieldset is disabled as well
    // as hidden: a hidden control still takes part in the browser's own
    // validation, so a number left out of range on the approval side would
    // refuse to submit a rejection while pointing at a box nobody can see. A
    // disabled fieldset is not sent either, which is what a rejection wants.
    this.hoursTargets.forEach((element) => { element.hidden = kind !== "approve" })
    this.hoursFieldsTargets.forEach((element) => { element.disabled = kind !== "approve" })
  }
}
