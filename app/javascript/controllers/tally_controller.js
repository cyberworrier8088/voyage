// Animates sidebar tallies when they increase. Remembers last value in sessionStorage per tab.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["count"]
  static values = { key: String, amount: Number, duration: { type: Number, default: 700 } }

  connect() {
    const seen = this.#seen()
    this.#remember(this.amountValue)

    if (seen === null || seen >= this.amountValue) return
    if (this.#reducedMotion) return

    this.#gain(this.amountValue - seen)
    this.#countUp(seen, this.amountValue)
    this.element.classList.add("is-gaining")
    this.element.addEventListener("animationend", () => this.element.classList.remove("is-gaining"),
                                  { once: true })
  }

  disconnect() {
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  #seen() {
    try {
      const raw = sessionStorage.getItem(this.#slot)
      return raw === null ? null : Number(raw)
    } catch {
      return null
    }
  }

  #remember(value) {
    try {
      sessionStorage.setItem(this.#slot, String(value))
    } catch {
      /* nothing to do: the animation is the only thing that is lost */
    }
  }

  get #slot() {
    return `tally:${this.keyValue}`
  }

  get #reducedMotion() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  #countUp(from, to) {
    const started = performance.now()

    const step = (now) => {
      const through = Math.min(1, (now - started) / this.durationValue)
      const eased = 1 - Math.pow(1 - through, 3)
      this.countTarget.textContent = Math.round(from + ((to - from) * eased)).toLocaleString()

      if (through < 1) this.frame = requestAnimationFrame(step)
    }

    this.frame = requestAnimationFrame(step)
  }

  #gain(delta) {
    const note = document.createElement("span")
    note.className = "tally__gain"
    note.setAttribute("aria-hidden", "true")
    note.textContent = `+${delta.toLocaleString()}`
    note.addEventListener("animationend", () => note.remove())
    this.element.appendChild(note)
  }
}
