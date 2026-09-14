import { Controller } from "@hotwired/stimulus"
import { strike } from "impact"
import { burst } from "sparks"
import { chime } from "sound"
import { reducedMotion } from "settings"

export default class extends Controller {
  static targets = ["step"]
  static STAGED = "outcome--staged"
  static values = {
    tier: { type: Number, default: 0 },
    once: String
  }

  static BEAT = 260

  connect() {
    this.timers = []
    this.frame = null

    if (!this.shouldPlay) {
      this.stepTargets.forEach((step) => this.reveal(step, false))
      return
    }

    this.spend()
    this.element.dataset.outcomePlayed = ""
    this.element.classList.add(this.constructor.STAGED)
    this.stepTargets.forEach((step) => step.classList.add("outcome__step--waiting"))

    this.frame = requestAnimationFrame(() => this.play())

    document.addEventListener("keydown", this.onKeydown)
    this.element.addEventListener("click", this.skip)
  }

  disconnect() {
    // Finishes the sequence so Turbo doesn't cache a half-revealed panel.
    this.finish()
  }

  play() {
    this.land(this.element)

    this.stepTargets.forEach((step, index) => {
      this.timers.push(
        setTimeout(() => this.reveal(step, index === this.stepTargets.length - 1),
                   index * this.constructor.BEAT)
      )
    })

    this.timers.push(
      setTimeout(() => this.finish(), this.stepTargets.length * this.constructor.BEAT)
    )
  }

  reveal(step, last) {
    step.classList.remove("outcome__step--waiting")

    if (last && this.tierValue > 0 && this.stepTargets.length > 1) this.land(step)
  }

  land(element) {
    if (this.tierValue <= 0) return

    strike(element, { tier: this.tierValue })
    burst(element, { tier: this.tierValue })
    chime(this.tierValue)
  }

  skip = () => {
    this.finish()
  }

  onKeydown = (event) => {
    if (event.key === "Escape") this.finish()
  }

  finish() {
    this.timers.forEach(clearTimeout)
    this.timers = []
    if (this.frame) cancelAnimationFrame(this.frame)
    this.frame = null

    document.removeEventListener("keydown", this.onKeydown)
    this.element.removeEventListener("click", this.skip)

    this.element.classList.remove(this.constructor.STAGED)
    this.stepTargets.forEach((step) => this.reveal(step, false))
  }

  get shouldPlay() {
    return !reducedMotion() && this.stepTargets.length > 0 && !this.spent
  }

  get key() {
    return this.hasOnceValue ? `keep:outcome:${this.onceValue}` : null
  }

  get spent() {
    if (!this.key) return false

    try {
      return window.sessionStorage.getItem(this.key) !== null
    } catch {
      return false
    }
  }

  spend() {
    if (!this.key) return

    try {
      window.sessionStorage.setItem(this.key, "1")
    } catch {
    }
  }
}
