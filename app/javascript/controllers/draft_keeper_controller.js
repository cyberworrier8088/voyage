import { Controller } from "@hotwired/stimulus"

// Keeps what somebody has typed into the new-submission form across the
// Hackatime handshake.
//
// Connecting Hackatime is a full round trip to another site, and the
// walkthrough asks for it while a half-written first project is on screen. A
// form that comes back empty from a button the app told them to press is the
// app losing their work, so the fields are stashed on the way out and put back
// on onboarding.
//
// sessionStorage and not localStorage: this is one tab's unfinished business,
// and it should not still be there tomorrow in another window.
export default class extends Controller {
  static targets = ["field"]
  static values = { key: String }

  connect() {
    this.restore()
    // Whatever was typed last is the truth, including over a value the server
    // filled in: the suggestion is a starting point, and typing over it is the
    // point of a starting point.
    this.fieldTargets.forEach((field) => field.addEventListener("input", this.save))
    // Cleared once the server has said yes, not on the way out: a submit the
    // server bounces wholesale (the round closing, the age gate) redirects
    // away, and clearing on `submit` had already thrown the text away by
    // the time the refusal landed.
    this.element.addEventListener("turbo:submit-end", this.clearOnSuccess)
  }

  disconnect() {
    this.fieldTargets.forEach((field) => field.removeEventListener("input", this.save))
    this.element.removeEventListener("turbo:submit-end", this.clearOnSuccess)
  }

  // "Success" to Turbo includes a followed redirect, and the lock and age
  // gates bounce with one -- to the projects list, not to a project. Only a
  // landing on the created project's own page means the text was kept.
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
