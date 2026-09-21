import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "type", "platforms", "platform", "problem", "elsewhere", "elsewhereChoice",
                    "tutorialChoice", "tutorialLinks", "tutorialLink", "tutorialLinkRow", "tutorialLinkTemplate",
                    "tutorialProblem"]

  connect() {
    this.dialogTarget.hidden = true
    this.dialogTarget.classList.remove("gate--inline")
    this.dialogTarget.setAttribute("role", "dialog")
    this.dialogTarget.setAttribute("aria-modal", "true")
    this.typeChanged()
    this.elsewhereChanged()
    this.tutorialChanged()
  }

  elsewhereChanged() {
    if (!this.hasElsewhereTarget) return

    const yes = this.elsewhereChoiceTargets.some((radio) => radio.checked && radio.value === "true")
    this.elsewhereTarget.hidden = !yes
  }

  // Disabled, not just hidden, so a "no" posts no links at all.
  tutorialChanged() {
    if (!this.hasTutorialLinksTarget) return

    this.tutorialLinksTarget.hidden = !this.tutorialYes
    this.tutorialLinkTargets.forEach((input) => { input.disabled = !this.tutorialYes })
    this.tutorialProblemTarget.hidden = true
  }

  addTutorialLink() {
    this.tutorialLinksTarget.insertBefore(this.tutorialLinkTemplateTarget.content.cloneNode(true),
                                          this.tutorialLinkTemplateTarget)
    this.tutorialLinkTargets.at(-1)?.focus()
  }

  // A lone row is cleared rather than removed, so "yes" always has somewhere to type.
  removeTutorialLink(event) {
    const row = event.target.closest("[data-ship-dialog-target~='tutorialLinkRow']")
    if (this.tutorialLinkRowTargets.length <= 1) {
      row.querySelector("input").value = ""
    } else {
      row.remove()
    }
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
    if (this.software && !this.platformTargets.some((box) => box.checked)) {
      event.preventDefault()
      this.problemTarget.hidden = false
      this.platformTargets[0]?.focus()
      return
    }

    if (this.tutorialYes && !this.tutorialLinkTargets.some((input) => input.value.trim())) {
      event.preventDefault()
      this.tutorialProblemTarget.hidden = false
      this.tutorialLinkTargets[0]?.focus()
    }
  }

  get software() {
    return this.typeTargets.find((radio) => radio.checked)?.value === "software"
  }

  get tutorialYes() {
    return this.tutorialChoiceTargets.some((radio) => radio.checked && radio.value === "true")
  }
}
