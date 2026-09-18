import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "type", "platforms", "platform", "problem", "elsewhere", "elsewhereChoice"]

  connect() {
    this.dialogTarget.hidden = true
    this.dialogTarget.classList.remove("gate--inline")
    this.dialogTarget.setAttribute("role", "dialog")
    this.dialogTarget.setAttribute("aria-modal", "true")
    this.typeChanged()
    this.elsewhereChanged()
  }

  elsewhereChanged() {
    if (!this.hasElsewhereTarget) return

    const yes = this.elsewhereChoiceTargets.some((radio) => radio.checked && radio.value === "true")
    this.elsewhereTarget.hidden = !yes
  }

  open(event) {
    event.preventDefault()
    this.dialogTarget.hidden = false
    this.dialogTarget.setAttribute("data-controller", "modal")
  }

  close() {
    this.dialogTarget.removeAttribute("data-controller")
    this.dialogTarget.hidden = true
  }

  typeChanged() {
    const software = this.software
    this.platformsTarget.hidden = !software
    this.platformTargets.forEach((box) => { box.disabled = !software })
    this.problemTarget.hidden = true
  }

  platformChanged() {
    this.problemTarget.hidden = true
  }

  // The browser can require a radio but not "at least one checkbox", so that rule
  // is checked here before the post goes out.
  guard(event) {
    if (!this.software || this.platformTargets.some((box) => box.checked)) return

    event.preventDefault()
    this.problemTarget.hidden = false
    this.platformTargets[0]?.focus()
  }

  get software() {
    return this.typeTargets.find((radio) => radio.checked)?.value === "software"
  }
}
