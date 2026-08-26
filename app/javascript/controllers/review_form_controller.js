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
  static targets = [
    "kind", "pane", "verdict", "button", "hours", "hoursFields",
    "hoursInput", "aiToggle", "justification", "internal", "quality"
  ]
  // What the platform worked out on its own: the tracked hours with AI-coded
  // time counted at a third. Anything else is the reviewer adjusting it.
  static values = { defaultHours: Number }

  connect() {
    this.show()
    this.hoursMoved()
  }

  // The one line explaining an adjustment appears when there is an adjustment
  // to explain, and not before. Unticking the AI reduction counts as one: it
  // changes the number just as typing over it does.
  hoursMoved() {
    if (!this.hasJustificationTarget) return

    const typed = this.hasHoursInputTarget ? Number(this.hoursInputTarget.value) : NaN
    const moved = Number.isFinite(typed) && typed !== this.defaultHoursValue
    const full = this.hasAiToggleTarget && !this.aiToggleTarget.checked

    this.justificationTarget.hidden = !(moved || full)
  }

  show() {
    const kind = this.kindTarget.value
    const decision = kind === "approve" || kind === "reject"
    const pane = decision ? "decision" : kind

    this.paneTargets.forEach((element) => {
      element.hidden = element.dataset.kind !== pane
    })

    // Both ticks beside the dropdown belong to one pane each, so they follow
    // the pane whichever way the dropdown moves. The hours are disabled as
    // well as hidden: a hidden control still takes part in the browser's own
    // validation, so a number out of range on the approval side would refuse
    // to send a rejection while pointing at a box nobody can see.
    this.internalTargets.forEach((element) => { element.hidden = kind !== "comment" })
    this.hoursTargets.forEach((element) => { element.hidden = kind !== "approve" })
    // The gem tick is an approval's to make. Hidden on the way out and
    // unticked with it, so a reviewer who ticks it, changes their mind and
    // sends the work back does not quietly award a gem anyway.
    this.qualityTargets.forEach((element) => {
      element.hidden = kind !== "approve"
      if (element.hidden) element.querySelectorAll("input").forEach((box) => { box.checked = false })
    })
    this.hoursFieldsTargets.forEach((element) => { element.disabled = kind !== "approve" })

    if (!decision) return

    if (this.hasVerdictTarget) this.verdictTarget.value = kind
    this.buttonTargets.forEach((element) => {
      element.hidden = element.dataset.verdict !== kind
    })
  }
}
