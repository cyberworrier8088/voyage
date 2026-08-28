import { Controller } from "@hotwired/stimulus"

// Preserves the new-submission form's fields across the Hackatime OAuth
// round trip (a full page navigation away and back). sessionStorage, not
// localStorage, since this is scoped to one tab and shouldn't persist.
export default class extends Controller {
  static targets = ["field"]
  static values = { key: String }

  connect() {
    this.restore()
    this.fieldTargets.forEach((field) => field.addEventListener("input", this.save))
    // Cleared on submit *success*, not on submit itself: clearing eagerly
    // would lose the text if the server bounces the submission (round
    // closed, age gate).
    this.element.addEventListener("turbo:submit-end", this.clearOnSuccess)
  }

  disconnect() {
    this.fieldTargets.forEach((field) => field.removeEventListener("input", this.save))
    this.element.removeEventListener("turbo:submit-end", this.clearOnSuccess)
  }

  // Turbo "success" includes a followed redirect, and lock/age-gate bounces
  // redirect to the projects list rather than a project page — only landing
  // on a created project's own page confirms the submission actually went through.
  clearOnSuccess = (event) => {
    if (!event.detail?.success) return

    const url = event.detail.fetchResponse?.response?.url || ""
    if (/\/projects\/\d+/.test(url)) this.clear()
  }

  save = () => {
    const kept = {}
    this.fieldTargets.forEach((field) => { kept[field.name] = field.value })

    try {
      sessionStorage.setItem(this.keyValue, JSON.stringify(kept))
    } catch {
      // A full or disabled store is not worth breaking a form over.
    }
  }

  restore() {
    let kept
    try {
      kept = JSON.parse(sessionStorage.getItem(this.keyValue) || "null")
    } catch {
      return
    }
    if (!kept) return

    this.fieldTargets.forEach((field) => {
      const value = kept[field.name]
      if (value) field.value = value
    })
  }

  // The form has been handed over, so the copy is somebody else's problem now.
  clear = () => {
    try {
      sessionStorage.removeItem(this.keyValue)
    } catch {
      // Same as above.
    }
  }
}
