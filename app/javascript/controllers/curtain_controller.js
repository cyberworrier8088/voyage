import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"

// Page-transition wipe/loading screen. State lives on <html>, not the
// element that opened it: Turbo replaces the whole <body> on a visit, so the
// element that started the transition is gone by the time it should finish.
export default class extends Controller {
  static CLOSED = "keep-curtained"
  static SLOW = "keep-curtained--slow"
  // Visits under this duration read as a plain wipe, no loading screen.
  static PATIENCE = 420
  // Hard cap so a curtain can never get stuck closed.
  static SAFETY = 6000

  connect() {
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) {
      // Wait a frame so the class removal isn't in the same paint it was added in.
      requestAnimationFrame(() => this.open())
    }

    // Listens on `document`, not this element: turbo:visit fires on the way
    // *out* of this page, after this controller's body may already be gone.
    document.addEventListener("turbo:visit", this.close)
    document.addEventListener("turbo:submit-start", this.close)
    // Not turbo:submit-end: that fires before the redirect a successful
    // submit triggers, which would open the curtain one frame too early.
    document.addEventListener("turbo:load", this.open)
    document.addEventListener("turbo:render", this.open)
    document.addEventListener("turbo:frame-load", this.open)
    document.addEventListener("turbo:fetch-request-error", this.open)
  }

  disconnect() {
    document.removeEventListener("turbo:visit", this.close)
    document.removeEventListener("turbo:submit-start", this.close)
    document.removeEventListener("turbo:load", this.open)
    document.removeEventListener("turbo:render", this.open)
    document.removeEventListener("turbo:frame-load", this.open)
    document.removeEventListener("turbo:fetch-request-error", this.open)
    clearTimeout(this.slowTimer)
    clearTimeout(this.safetyTimer)
  }

  // A turbo-frame submit swaps only part of the page — no navigation event
  // fires, and a full-screen curtain would be wrong for a partial redraw.
  // `data-turbo-frame="_top"` means "escape the frame", so that still curtains.
  static framed(event) {
    const target = event?.target
    if (!(target instanceof Element)) return false

    const named = target.getAttribute("data-turbo-frame")
    if (named) return named !== "_top"

    return Boolean(target.closest("turbo-frame"))
  }

  close = (event) => {
    if (!enabled(SETTINGS.transitions)) return
    if (this.constructor.framed(event)) return
    // Already closed: a redirect chained onto a submit. Don't restart timers.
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
