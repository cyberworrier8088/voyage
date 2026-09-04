import { Controller } from "@hotwired/stimulus"

// The ship confirmation: type (software/hardware) and, for software, the
// platforms it runs on. Same shape as `checkout`: the dialog ships inline
// for no-JS browsers and `data-controller="modal"` is wired on open, so a
// page without scripts is never sealed behind a modal it can't dismiss.
export default class extends Controller {
  static targets = ["dialog", "type", "platforms", "platform", "error"]

  connect() {
    this.dialogTarget.hidden = true
    this.dialogTarget.classList.remove("gate--inline")
    this.dialogTarget.setAttribute("role", "dialog")
    this.dialogTarget.setAttribute("aria-modal", "true")
    this.typeChanged()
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

  // Disabled as well as hidden so a hardware ship posts no platforms at all.
  typeChanged() {
    const software = this.software
    this.platformsTarget.hidden = !software
    this.platformTargets.forEach((box) => { box.disabled = !software })
    this.errorTarget.hidden = true
  }

  platformChanged() {
    this.errorTarget.hidden = true
  }

  // The browser can require a radio but not "at least one checkbox", so
  // that rule is checked here, in place, before the post goes out.
  guard(event) {
    if (!this.software || this.platformTargets.some((box) => box.checked)) return

    event.preventDefault()
    this.errorTarget.hidden = false
    this.platformTargets[0]?.focus()
  }

  get software() {
    return this.typeTargets.find((radio) => radio.checked)?.value === "software"
  }
}
