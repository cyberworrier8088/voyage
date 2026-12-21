import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "kind", "pane", "verdict", "button", "hours", "hoursFields",
    "hoursInput", "aiToggle", "justification", "internal", "quality",
    "hardware", "hardwareItem", "hardwareComponent", "hardwareOverride", "hardwareError",
    "rejectionTemplates", "message", "was", "openNext", "total", "totalLabel", "hoursLabel", "hourCoins",
    "preview", "previewVerdict", "previewHours", "previewWas", "previewMessage", "previewJustification",
    "previewApproveOnly", "previewCoins", "devlogCoins"
  ]
  static values = { defaultHours: Number, coinsPerHour: Number, exactSeconds: Array }

  connect() {
    this.show()
    this.hoursMoved()
    this.hardwareComponentChanged()
  }

  hoursMoved() {
    this.updateTotal()
    if (!this.hasJustificationTarget) return

    const typed = this.hasHoursInputTarget ? Number(this.hoursInputTarget.value) : NaN
    const moved = Number.isFinite(typed) && typed !== this.defaultHoursValue
    const full = this.hasAiToggleTarget && !this.aiToggleTarget.checked

    this.justificationTarget.hidden = !(moved || full)
    if (this.hasWasTarget) this.wasTarget.hidden = !moved
  }

  guardHardware(event) {
    if (!this.hasHardwareTarget || this.hardwareTarget.hidden) return
    if (this.hasHardwareOverrideTarget && this.hardwareOverrideTarget.checked) return

    const missing = this.hardwareItemTargets.filter((row) =>
      !row.hidden && !Array.from(row.querySelectorAll("input[type=checkbox]")).some((box) => box.checked)
    )
    if (missing.length === 0) return

    event.preventDefault()
    this.hardwareErrorTarget.hidden = false
    missing[0].querySelector("input[type=checkbox]")?.focus()
  }

  preview(event) {
    if (this.confirmed || event.defaultPrevented || !this.hasPreviewTarget) return

    event.preventDefault()
    const approve = this.verdictTarget.value === "approve"
    const form = event.target

    this.previewVerdictTarget.textContent = approve ? "Approve" : "Reject"
    this.previewApproveOnlyTargets.forEach((element) => { element.hidden = !approve })
    this.previewMessageTarget.textContent = this.messageTarget.value
    if (approve) {
      const hours = Number(this.hoursInputTarget.value)
      this.previewHoursTarget.textContent = `${hours.toFixed(2)}h`
      this.previewWasTarget.textContent =
        hours === this.defaultHoursValue ? "" : `(was ${this.defaultHoursValue.toFixed(2)}h)`
      if (this.hasPreviewCoinsTarget) this.previewCoinsTarget.textContent = this.coinsLabel(hours)
      this.previewJustificationTarget.textContent = form.elements["review_decision[justification]"].value
    }

    this.previewTarget.showModal()
  }

  // Mirrors ReviewDecision#typed_seconds: a typed hundredth that matches computed, tracked or maximum hours pays their exact seconds.
  hourCoins(hours) {
    const exact = this.exactSecondsValue.find((seconds) => (seconds / 3600).toFixed(2) === hours.toFixed(2))
    return Math.floor((exact === undefined ? hours : exact / 3600) * this.coinsPerHourValue)
  }

  coinsLabel(hours) {
    const devlogCoins = this.hasDevlogCoinsTarget ? Number(this.devlogCoinsTarget.textContent) : 0
    const coins = this.hourCoins(hours) + devlogCoins
    return `${coins} ${coins === 1 ? "coin" : "coins"}`
  }

  // A devlog verdict replaces the figure through a Turbo Stream.
  devlogCoinsTargetConnected() {
    this.updateTotal()
  }

  updateTotal() {
    if (!this.hasTotalTarget || !this.hasHoursInputTarget) return

    const typed = this.hoursInputTarget.value.trim()
    const hours = Number(typed)
    this.totalTarget.hidden = this.kind !== "approve" || typed === "" || !Number.isFinite(hours)
    if (this.totalTarget.hidden) return

    this.totalLabelTarget.textContent = `${hours.toFixed(2)}h · ${this.coinsLabel(hours)}`
    this.hoursLabelTarget.textContent = `${hours.toFixed(2)}h × ${this.coinsPerHourValue}`
    this.hourCoinsTarget.textContent = this.hourCoins(hours)
  }

  get kind() {
    return this.hasKindTarget ? this.kindTarget.value : "comment"
  }

  send(event) {
    this.confirmed = true
    if (this.hasOpenNextTarget) this.openNextTarget.value = event.params.next ? "1" : "0"
    this.previewTarget.closest("form").requestSubmit()
  }

  hardwareChanged() {
    if (this.hasHardwareErrorTarget) this.hardwareErrorTarget.hidden = true
  }

  // A component-gated row only shows, and only counts toward the checklist, once its component is picked.
  hardwareComponentChanged() {
    if (!this.hasHardwareComponentTarget) return

    const picked = this.hardwareComponentTargets.filter((box) => box.checked).map((box) => box.dataset.component)

    this.hardwareItemTargets.forEach((row) => {
      const component = row.dataset.component
      if (!component) return

      const show = picked.includes(component)
      row.hidden = !show
      row.querySelectorAll("input[type=checkbox]").forEach((box) => {
        box.disabled = !show
        if (!show) box.checked = false
      })
    })

    this.hardwareChanged()
  }

  applyTemplate(event) {
    const select = event.currentTarget
    const text = select.value
    if (!text) return

    const current = this.messageTarget.value.trim()
    const alreadyATemplate = [ ...select.options ].some((option) => option.value && option.value === current)

    if (current && current !== text && !alreadyATemplate) {
      if (!window.confirm("Replace what's already written in the comment box?")) {
        select.value = ""
        return
      }
    }

    this.messageTarget.value = text
    this.messageTarget.dispatchEvent(new Event("input", { bubbles: true }))
    this.messageTarget.focus()
  }

  show() {
    const kind = this.kind
    const decision = kind === "approve" || kind === "reject"
    const pane = decision ? "decision" : kind

    this.paneTargets.forEach((element) => {
      element.hidden = element.dataset.kind !== pane
    })

    this.internalTargets.forEach((element) => { element.hidden = kind !== "comment" })
    this.hoursTargets.forEach((element) => { element.hidden = kind !== "approve" })
    // Unticked on hide, so switching away from approve can't silently leave a gem award queued up.
    this.qualityTargets.forEach((element) => {
      element.hidden = kind !== "approve"
      if (element.hidden) element.querySelectorAll("input").forEach((box) => { box.checked = false })
    })
    // Hidden and disabled together: a rejection posts no checklist at all.
    this.hardwareTargets.forEach((element) => {
      element.hidden = kind !== "approve"
      element.disabled = kind !== "approve"
    })
    if (kind !== "approve" && this.hasHardwareErrorTarget) this.hardwareErrorTarget.hidden = true
    this.rejectionTemplatesTargets.forEach((element) => { element.hidden = kind !== "reject" })
    this.updateTotal()
    // Disabled, not just hidden: a hidden-but-enabled invalid input blocks submission of an unrelated verdict.
    this.hoursFieldsTargets.forEach((element) => { element.disabled = kind !== "approve" })

    if (!decision) return

    if (this.hasVerdictTarget) this.verdictTarget.value = kind
    this.buttonTargets.forEach((element) => {
      element.hidden = element.dataset.verdict !== kind
    })
  }
}
