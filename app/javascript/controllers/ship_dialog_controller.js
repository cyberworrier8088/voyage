import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "error", "platform", "problem", "elsewhere", "elsewhereChoice",
                    "tutorialChoice", "tutorialLinks", "tutorialLink", "tutorialLinkRow", "tutorialLinkTemplate",
                    "tutorialProblem", "lockedTutorialLink", "submit"]

  connect() {
    this.elsewhereChanged()
    this.tutorialChanged()
  }

  refresh() {
    if (!this.hasSubmitTarget) return

    this.submitTarget.disabled = this.checksBlocking || !this.complete
  }

  // validity.valid, not checkValidity(), so no invalid events fire while the member is still filling in.
  get complete() {
    const fields = Array.from(this.submitTarget.form.elements)
    if (!fields.every((field) => !field.willValidate || field.validity.valid)) return false
    if (this.hasPlatformTarget && !this.platformTargets.some((box) => box.checked)) return false

    return !this.tutorialYes || this.hasLockedTutorialLinkTarget ||
      this.tutorialLinkTargets.some((input) => input.value.trim())
  }

  get checksBlocking() {
    return this.element.querySelector("[data-controller~='check-run']")?.dataset.checkRunBlockingValue === "true"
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
    this.refresh()
  }

  addTutorialLink() {
    this.tutorialLinksTarget.insertBefore(this.tutorialLinkTemplateTarget.content.cloneNode(true),
                                          this.tutorialLinkTemplateTarget)
    this.tutorialLinkTargets.at(-1)?.focus()
    this.refresh()
  }

  // A lone row is cleared rather than removed, so "yes" always has somewhere to type.
  removeTutorialLink(event) {
    const row = event.target.closest("[data-ship-dialog-target~='tutorialLinkRow']")
    if (this.tutorialLinkRowTargets.length <= 1) {
      row.querySelector("input").value = ""
    } else {
      row.remove()
    }
    this.refresh()
  }

  open(event) {
    event.preventDefault()
    this.dialogTarget.showModal()
  }

  closed() {
    this.errorTarget.replaceChildren()
  }

  platformChanged() {
    this.problemTarget.hidden = true
  }

  // The browser can require a radio but not "at least one checkbox", so that rule
  // is checked here before the post goes out.
  guard(event) {
    if (this.hasPlatformTarget && !this.platformTargets.some((box) => box.checked)) {
      event.preventDefault()
      this.problemTarget.hidden = false
      this.platformTargets[0]?.focus()
      return
    }

    if (this.tutorialYes && !this.hasLockedTutorialLinkTarget &&
        !this.tutorialLinkTargets.some((input) => input.value.trim())) {
      event.preventDefault()
      this.tutorialProblemTarget.hidden = false
      this.tutorialLinkTargets[0]?.focus()
    }
  }

  get tutorialYes() {
    return this.tutorialChoiceTargets.some((input) => (input.type === "hidden" || input.checked) && input.value === "true")
  }
}
