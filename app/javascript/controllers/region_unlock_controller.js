import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

// Matches the hatch fade's delay plus duration in application.css.
const OPENING_MS = 1800
const BOOK_CLOSE_LIMIT_MS = 1500

// The first visit only records what's already open, so existing members don't see every region animate at once.
export default class extends Controller {
  static targets = ["overlay", "tour"]
  static values = { user: Number, regions: Array }

  connect() {
    const key = this.storageKey
    const stored = this.read(key)
    this.write(key, [...new Set([...(stored || []), ...this.regionsValue])])
    if (stored === null || this.reducedMotion) return

    this.regionsValue.filter((id) => !stored.includes(id)).forEach((id) => this.play(id))
  }

  get storageKey() {
    return `voyage:seen-unlocks:${this.userValue}`
  }

  play(id) {
    const overlay = this.overlayTargets.find((target) => target.dataset.region === String(id))
    if (overlay) this.open(overlay)
  }

  // The journal covers the map, so the first region opens only after the journal's closing transitions end.
  openAfterTour() {
    if (!this.hasTourTarget) return

    const key = this.storageKey
    this.write(key, [...new Set([...(this.read(key) || []), this.tourTarget.dataset.region])])

    requestAnimationFrame(() => {
      const book = document.querySelector(".home-book")
      const closing = (book?.getAnimations({ subtree: true }) || [])
        .filter((animation) => animation instanceof CSSTransition)
        .map((animation) => animation.finished)
      const limit = new Promise((resolve) => setTimeout(resolve, BOOK_CLOSE_LIMIT_MS))

      Promise.race([Promise.allSettled(closing), limit]).then(() => {
        if (this.hasTourTarget) this.open(this.tourTarget)
      })
    })
  }

  open(overlay) {
    if (this.reducedMotion) return this.opened(overlay)

    // SVG elements have no `hidden` property, so the attribute is removed directly.
    overlay.removeAttribute("hidden")
    overlay.classList.add("is-opening")
    setTimeout(() => this.opened(overlay), OPENING_MS)
  }

  opened(overlay) {
    const marker = overlay.parentElement?.querySelector(".map-alert")
    overlay.remove()
    marker?.classList.add("map-alert--arriving")
    this.dispatch("opened", { target: window })
  }

  get reducedMotion() {
    return reducedMotion()
  }

  read(key) {
    try {
      const value = JSON.parse(localStorage.getItem(key))
      return Array.isArray(value) ? value : null
    } catch {
      return null
    }
  }

  write(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)) } catch {}
  }
}
