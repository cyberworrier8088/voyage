import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["status"]
  static values = { dirty: Boolean }

  connect() {
    this.warnOnUnload = this.warnOnUnload.bind(this)
    this.warnOnVisit = this.warnOnVisit.bind(this)
    this.cleanOnSubmit = this.cleanOnSubmit.bind(this)
    window.addEventListener("beforeunload", this.warnOnUnload)
    document.addEventListener("turbo:before-visit", this.warnOnVisit)
    // Fires after any turbo-confirm is accepted, so a cancelled delete keeps the warning.
    document.addEventListener("turbo:submit-start", this.cleanOnSubmit)
    if (this.dirtyValue) this.showStatus()
  }

  disconnect() {
    window.removeEventListener("beforeunload", this.warnOnUnload)
    document.removeEventListener("turbo:before-visit", this.warnOnVisit)
    document.removeEventListener("turbo:submit-start", this.cleanOnSubmit)
  }

  // Buttons in the save bar can submit a separate form through the form attribute.
  cleanOnSubmit(event) {
    const submitter = event.detail.formSubmission.submitter
    if (event.target === this.element || this.element.contains(submitter)) this.dirtyValue = false
  }

  mark(event) {
    if (!this.element.contains(event.target)) return
    this.dirtyValue = true
    this.showStatus()
  }

  showStatus() {
    if (this.hasStatusTarget) this.statusTarget.hidden = false
  }

  warnOnUnload(event) {
    if (!this.dirtyValue) return
    event.preventDefault()
    event.returnValue = ""
  }

  warnOnVisit(event) {
    if (this.dirtyValue && !window.confirm("Leave without saving your changes?")) event.preventDefault()
  }
}
