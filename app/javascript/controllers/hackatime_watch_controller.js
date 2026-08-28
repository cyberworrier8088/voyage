import { Controller } from "@hotwired/stimulus"

// Polls for Hackatime being connected via a handshake opened in another tab
// (so the submission form stays on screen), then swaps in the project picker.
export default class extends Controller {
  static targets = ["frame"]
  static values = { statusUrl: String, pickerUrl: String }

  static EVERY = 3000
  // Stop polling after 10 minutes so an abandoned tab doesn't poll forever.
  static UNTIL = 10 * 60 * 1000

  disconnect() {
    this.stop()
  }

  start() {
    if (this.timer) return

    this.startedAt = Date.now()
    this.timer = setInterval(this.check, this.constructor.EVERY)
  }

  stop() {
    clearInterval(this.timer)
    this.timer = null
  }

  check = async () => {
    if (Date.now() - this.startedAt > this.constructor.UNTIL) return this.stop()

    try {
      const response = await fetch(this.statusUrlValue, {
        headers: { Accept: "application/json" },
        credentials: "same-origin"
      })
      if (!response.ok) return

      const { connected } = await response.json()
      if (connected) this.arrived()
    } catch {
      // Ignore; retries in 3s.
    }
  }

  arrived() {
    this.stop()
    this.frameTarget.addEventListener("turbo:frame-load", this.announce, { once: true })
    this.frameTarget.src = this.pickerUrlValue
  }

  announce = () => {
    document.dispatchEvent(new CustomEvent("tour:changed", { bubbles: false }))
  }
}
