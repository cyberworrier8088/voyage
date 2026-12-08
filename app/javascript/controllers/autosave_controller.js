import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["field"]
  static values = { url: String, delay: { type: Number, default: 800 } }

  connect() {
    this.saved = this.snapshot()
    this.element.addEventListener("input", this.schedule)
    this.element.addEventListener("submit", this.holdSubmit)
    this.element.addEventListener("turbo:submit-end", this.resumeAfterFailure)
    document.addEventListener("visibilitychange", this.flushWhenHidden)
    window.addEventListener("pagehide", this.flush)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.element.removeEventListener("input", this.schedule)
    this.element.removeEventListener("submit", this.holdSubmit)
    this.element.removeEventListener("turbo:submit-end", this.resumeAfterFailure)
    document.removeEventListener("visibilitychange", this.flushWhenHidden)
    window.removeEventListener("pagehide", this.flush)
  }

  schedule = () => {
    if (this.submitting) return

    clearTimeout(this.timer)
    this.timer = setTimeout(this.flush, this.delayValue)
  }

  flushWhenHidden = () => {
    if (document.visibilityState === "hidden") this.flush()
  }

  flush = () => {
    clearTimeout(this.timer)
    if (this.submitting) return

    const values = this.snapshot()
    if (values === this.saved) return

    this.saved = values
    const body = new FormData()
    this.fieldTargets.forEach((field) => body.append(field.name, field.value))
    this.inFlight = fetch(this.urlValue, {
      method: "PATCH",
      body,
      keepalive: true,
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    }).then((response) => { if (!response.ok) this.saved = null })
      .catch(() => { this.saved = null })
  }

  // A save still in flight could recreate the draft after the post deletes it, so the post waits for it.
  holdSubmit = (event) => {
    clearTimeout(this.timer)
    if (this.submitting || !this.inFlight) {
      this.submitting = true
      return
    }

    event.preventDefault()
    event.stopImmediatePropagation()
    const submitter = event.submitter
    this.inFlight.finally(() => {
      this.inFlight = null
      this.submitting = true
      this.element.requestSubmit(submitter)
    })
  }

  resumeAfterFailure = (event) => {
    if (!event.detail?.success) this.submitting = false
  }

  snapshot() {
    return JSON.stringify(this.fieldTargets.map((field) => field.value))
  }
}
