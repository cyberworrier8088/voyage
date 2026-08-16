import { Controller } from "@hotwired/stimulus"

// Watches for Hackatime being connected in another tab, and swaps the picker
// in when it is.
//
// The handshake opens in a new tab rather than navigating this one, because it
// is asked for while a half-written submission is on screen and the walkthrough
// is standing next to it. Nothing here can see that other tab, so the only way
// to know it worked is to ask the server, which is what this does.
export default class extends Controller {
  static targets = ["frame"]
  static values = { statusUrl: String, pickerUrl: String }

  // Slow enough not to be a hammer, fast enough that somebody who comes back
  // to this tab is not looking at a stale page. Given up on after ten minutes:
  // by then they have closed the other tab or given up themselves, and a poll
  // running all afternoon is a poll nobody asked for.
  static EVERY = 3000
  static UNTIL = 10 * 60 * 1000

  disconnect() {
    this.stop()
  }

  // Fired by the connect button, which submits the handshake into a new tab in
  // the same breath.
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
      // A failed poll is not worth telling anybody about. The next one is in
      // three seconds.
    }
  }

  // Loading the frame replaces the connect button with the list of projects.
  // The walkthrough is told once that has actually landed, so the step it moves
  // to is pointing at something that is on the page.
  arrived() {
    this.stop()
    this.frameTarget.addEventListener("turbo:frame-load", this.announce, { once: true })
    this.frameTarget.src = this.pickerUrlValue
  }

  announce = () => {
    document.dispatchEvent(new CustomEvent("tour:changed", { bubbles: false }))
  }
}
