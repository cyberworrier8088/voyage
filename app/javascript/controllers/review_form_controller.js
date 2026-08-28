import { Controller } from "@hotwired/stimulus"

// Review panel dropdown: shows the matching form pane for the picked kind.
// Each pane is a separate <form>, not one form with rewritten action/fields,
// so a hidden pane's fields are simply never submitted.
// Approve/reject share one pane, differing only in verdict value and button.
export default class extends Controller {
  static targets = [
    "kind", "pane", "verdict", "button", "hours", "hoursFields",
    "hoursInput", "aiToggle", "justification", "internal", "quality"
  ]
  // Server-computed default: tracked hours with AI-coded time counted at 1/3.
  static values = { defaultHours: Number }

  connect() {
    this.show()
    this.hoursMoved()
  }

  // Shown only when hours actually changed — unticking the AI reduction
  // counts as a change, same as typing over the number.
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

    this.internalTargets.forEach((element) => { element.hidden = kind !== "comment" })
    this.hoursTargets.forEach((element) => { element.hidden = kind !== "approve" })
    // Unticked on hide, so switching away from approve can't silently leave
    // a gem award queued up.
    this.qualityTargets.forEach((element) => {
      element.hidden = kind !== "approve"
      if (element.hidden) element.querySelectorAll("input").forEach((box) => { box.checked = false })
    })
    // Disabled, not just hidden: a hidden-but-enabled invalid input would
    // block submission of an unrelated verdict via the browser's own validation.
    this.hoursFieldsTargets.forEach((element) => { element.disabled = kind !== "approve" })

    if (!decision) return

    if (this.hasVerdictTarget) this.verdictTarget.value = kind
    this.buttonTargets.forEach((element) => {
      element.hidden = element.dataset.verdict !== kind
    })
  }
}
