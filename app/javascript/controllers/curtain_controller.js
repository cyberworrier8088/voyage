import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"

// Module scope, not the instance: the controller that closes the curtain is gone after the body swap.
let coverEndsAt = 0

const SHOP = /^\/shop(\/|$)/
// turbo:visit can fire after the address bar already shows the destination, so the page on screen is tracked here.
let shownPath = location.pathname
document.addEventListener("turbo:load", () => { shownPath = location.pathname })

// State lives on <html>, not the element that opened it: Turbo replaces the whole <body> on a visit.
export default class extends Controller {
  static CLOSED = "keep-curtained"
  static SLOW = "keep-curtained--slow"
  static LIFTING = "keep-curtained-lifting"
  static PATIENCE = 420
  static SAFETY = 6000
  // Each transition plus the last row's stagger delay, from .curtain__row in application.css.
  // LIFT_MS is not cleared on disconnect: turbo:render can start the lift on the outgoing body's controller.
  static LIFT_MS = 300 + 7 * 16
  static COVER_MS = 160 + 7 * 16

  connect() {
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) {
      requestAnimationFrame(() => this.rendered())
    }

    // Listens on `document`, not this element: turbo:visit fires on the way out, after this body may be gone.
    document.addEventListener("turbo:visit", this.close)
    document.addEventListener("turbo:before-render", this.hold)
    document.addEventListener("turbo:load", this.open)
    document.addEventListener("turbo:render", this.rendered)
    document.addEventListener("turbo:frame-load", this.open)
    document.addEventListener("turbo:fetch-request-error", this.open)
  }

  disconnect() {
    document.removeEventListener("turbo:visit", this.close)
    document.removeEventListener("turbo:before-render", this.hold)
    document.removeEventListener("turbo:load", this.open)
    document.removeEventListener("turbo:render", this.rendered)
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

  static withinShop(event) {
    const to = event?.detail?.url
    if (!to) return false

    return SHOP.test(shownPath) && SHOP.test(new URL(to, location.href).pathname)
  }

  close = (event) => {
    if (!enabled(SETTINGS.transitions)) return
    if (this.constructor.framed(event)) return
    if (this.constructor.withinShop(event)) return
    if (document.documentElement.classList.contains(this.constructor.CLOSED)) return

    clearTimeout(this.liftTimer)
    document.documentElement.classList.remove(this.constructor.LIFTING)
    document.documentElement.classList.add(this.constructor.CLOSED)
    coverEndsAt = performance.now() + this.constructor.COVER_MS
    this.slowTimer = setTimeout(() => {
      document.documentElement.classList.add(this.constructor.SLOW)
    }, this.constructor.PATIENCE)
    this.safetyTimer = setTimeout(this.open, this.constructor.SAFETY)
  }

  // Swapping the body mid-cover throws away the rows' running transition, so the new rows would snap shut.
  hold = (event) => {
    if (!document.documentElement.classList.contains(this.constructor.CLOSED)) return
    const wait = coverEndsAt - performance.now()
    if (wait <= 0) return

    event.preventDefault()
    setTimeout(event.detail.resume, wait)
  }

  // A cached preview is replaced by the fetched page, which would swap the body again mid-lift.
  rendered = () => {
    if (!document.documentElement.hasAttribute("data-turbo-preview")) this.open()
  }

  open = () => {
    clearTimeout(this.slowTimer)
    clearTimeout(this.safetyTimer)
    const html = document.documentElement
    if (!html.classList.contains(this.constructor.CLOSED)) return

    // Rows inserted by the body swap have no computed style yet; without one, the lift transition is skipped.
    document.querySelector(".curtain")?.getBoundingClientRect()

    html.classList.remove(this.constructor.CLOSED, this.constructor.SLOW)
    html.classList.add(this.constructor.LIFTING)
    clearTimeout(this.liftTimer)
    this.liftTimer = setTimeout(() => html.classList.remove(this.constructor.LIFTING), this.constructor.LIFT_MS)
  }
}
