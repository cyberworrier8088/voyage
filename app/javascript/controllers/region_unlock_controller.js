import { Controller } from "@hotwired/stimulus"

// Matches the hatch fade's delay plus duration in application.css.
const OPENING_MS = 1800

// The first visit only records what's already open, so existing members don't see every region animate at once.
export default class extends Controller {
  static targets = ["overlay"]
  static values = { user: Number, regions: Array }

  connect() {
    const key = `voyage:seen-unlocks:${this.userValue}`
    const stored = this.read(key)
    this.write(key, [...new Set([...(stored || []), ...this.regionsValue])])
    if (stored === null || matchMedia("(prefers-reduced-motion: reduce)").matches) return

    this.regionsValue.filter((id) => !stored.includes(id)).forEach((id) => this.play(id))
  }

  play(id) {
    const overlay = this.overlayTargets.find((target) => target.dataset.region === String(id))
    if (!overlay) return

    overlay.hidden = false
    overlay.classList.add("is-opening")
    setTimeout(() => overlay.remove(), OPENING_MS)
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
