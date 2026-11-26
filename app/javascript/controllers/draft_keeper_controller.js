import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["field"]
  static values = { key: String, sentTo: { type: String, default: "/projects/\\d+" } }

  connect() {
    this.restore()
    this.fieldTargets.forEach((field) => field.addEventListener("input", this.save))
    // Cleared on submit success, not on submit itself: clearing eagerly would lose the text if the server bounces it.
    this.element.addEventListener("turbo:submit-end", this.clearOnSuccess)
  }

  disconnect() {
    this.fieldTargets.forEach((field) => field.removeEventListener("input", this.save))
    this.element.removeEventListener("turbo:submit-end", this.clearOnSuccess)
  }

  // Turbo "success" includes a bounced redirect too, so only a redirect to a page matching sentTo confirms it went through.
  clearOnSuccess = (event) => {
    if (!event.detail?.success) return

    const url = event.detail.fetchResponse?.response?.url || ""
    if (new RegExp(this.sentToValue).test(new URL(url, window.location.href).pathname)) this.clear()
  }

  save = () => {
    const kept = {}
    this.fieldTargets.forEach((field) => { kept[field.name] = field.value })

    try {
      sessionStorage.setItem(this.keyValue, JSON.stringify(kept))
    } catch {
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

  clear = () => {
    try {
      sessionStorage.removeItem(this.keyValue)
    } catch {
    }
  }
}
