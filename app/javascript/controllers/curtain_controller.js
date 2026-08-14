import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"

// The wipe between pages, and the loading screen behind it.
//
// Turbo replaces the whole `<body>` on a visit, so the element that starts the
// transition is never the one that finishes it. The state lives on `<html>`
// instead, which survives the swap: closing is "put a class on the document",
// opening is "the next controller to connect notices it and plays the way out".
export default class extends Controller {
  static CLOSED = "keep-curtained"
  static SLOW = "keep-curtained--slow"
  // How long a visit has to take before the loading screen behind the curtain
  // has earned its place. Under this, a visit is a wipe.
  static PATIENCE = 420
  // A curtain that never opens is a black screen with no way past, which beats
  // any missing flourish for badness. Whatever happens to the visit, this drops
  // it.
  static SAFETY = 6000

  connect() {
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) {
      // A frame first, or the class comes off in the paint it went on in and
      // there is nothing to animate between.
      requestAnimationFrame(() => this.open())
    }

    // On `document`: `turbo:visit` fires on the way *out* of this page, and a
    // listener on a body about to be replaced is one nobody is left to call.
    document.addEventListener("turbo:visit", this.close)
    document.addEventListener("turbo:submit-start", this.close)
    // Every way a page can arrive — a form answered with a 422 renders in place
    // and never loads. Not `turbo:submit-end`, which fires on the way *into*
    // the redirect a successful submit ends with: opening there would part the
    // curtain for the one frame between the response and the visit it starts.
    document.addEventListener("turbo:load", this.open)
    document.addEventListener("turbo:render", this.open)
    document.addEventListener("turbo:fetch-request-error", this.open)
  }

  disconnect() {
    document.removeEventListener("turbo:visit", this.close)
    document.removeEventListener("turbo:submit-start", this.close)
    document.removeEventListener("turbo:load", this.open)
    document.removeEventListener("turbo:render", this.open)
    document.removeEventListener("turbo:fetch-request-error", this.open)
    clearTimeout(this.slowTimer)
    clearTimeout(this.safetyTimer)
  }

  close = () => {
    if (!enabled(SETTINGS.transitions)) return
    // Already closed means a redirect chaining onto a submit. One curtain, one
    // set of timers.
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) return

    document.documentElement.classList.add(this.constructor.CLOSED)
    this.slowTimer = setTimeout(() => {
      document.documentElement.classList.add(this.constructor.SLOW)
    }, this.constructor.PATIENCE)
    this.safetyTimer = setTimeout(this.open, this.constructor.SAFETY)
  }

  open = () => {
    clearTimeout(this.slowTimer)
    clearTimeout(this.safetyTimer)
    document.documentElement.classList.remove(this.constructor.CLOSED, this.constructor.SLOW)
  }
}
