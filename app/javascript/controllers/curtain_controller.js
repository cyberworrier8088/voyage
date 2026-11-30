import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"

// State lives on <html>, not the element that opened it: Turbo replaces the whole <body> on a visit.
export default class extends Controller {
  static CLOSED = "keep-curtained"
  static SLOW = "keep-curtained--slow"
  static LIFTING = "keep-curtained-lifting"
  static PATIENCE = 420
  static SAFETY = 6000
  // The lift transition plus the last row's stagger delay, from .curtain__row in application.css.
  // Not cleared on disconnect: turbo:render can start the lift on the outgoing body's controller.
  static LIFT_MS = 380 + 7 * 28

  connect() {
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) {
      requestAnimationFrame(() => this.open())
    }

    // Listens on `document`, not this element: turbo:visit fires on the way out, after this body may be gone.
    document.addEventListener("turbo:visit", this.close)
    document.addEventListener("turbo:load", this.open)
    document.addEventListener("turbo:render", this.open)
    document.addEventListener("turbo:frame-load", this.open)
    document.addEventListener("turbo:fetch-request-error", this.open)
  }

  disconnect() {
    document.removeEventListener("turbo:visit", this.close)
    document.removeEventListener("turbo:load", this.open)
    document.removeEventListener("turbo:render", this.open)
    document.removeEventListener("turbo:frame-load", this.open)
    document.removeEventListener("turbo:fetch-request-error", this.open)
    clearTimeout(this.slowTimer)
    clearTimeout(this.safetyTimer)
  }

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
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) return

    clearTimeout(this.liftTimer)
    document.documentElement.classList.remove(this.constructor.LIFTING)
    document.documentElement.classList.add(this.constructor.CLOSED)
    this.slowTimer = setTimeout(() => {
      document.documentElement.classList.add(this.constructor.SLOW)
    }, this.constructor.PATIENCE)
    this.safetyTimer = setTimeout(this.open, this.constructor.SAFETY)
  }

  open = () => {
    clearTimeout(this.slowTimer)
    clearTimeout(this.safetyTimer)
    const html = document.documentElement
    if (!html.classList.contains(this.constructor.CLOSED)) return

    html.classList.remove(this.constructor.CLOSED, this.constructor.SLOW)
    html.classList.add(this.constructor.LIFTING)
    clearTimeout(this.liftTimer)
    this.liftTimer = setTimeout(() => html.classList.remove(this.constructor.LIFTING), this.constructor.LIFT_MS)
  }
}
