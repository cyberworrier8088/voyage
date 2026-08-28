import { Controller } from "@hotwired/stimulus"
import { strike } from "impact"
import { burst } from "sparks"
import { chime } from "sound"
import { reducedMotion } from "settings"

// Reveals `step` targets one at a time. Every failure mode (no JS, a thrown
// error, reduced motion, a repeat visit) falls back to showing the whole
// panel at once rather than a half-revealed state. Step order comes from the
// template's DOM order, not this controller.
//
//   <div data-controller="outcome"
//        data-outcome-tier-value="2"
//        data-outcome-once-value="outcome-12-88">
//     <div data-outcome-target="step">…</div>
export default class extends Controller {
  static targets = ["step"]
  static STAGED = "outcome--staged"
  static values = {
    // 0 = silent (e.g. a rejection): no freeze, shards, or chime.
    tier: { type: Number, default: 0 },
    once: String
  }

  // Matches --dur-travel so this doesn't move at a different speed than the rest of the app.
  static BEAT = 260

  connect() {
    this.timers = []
    this.frame = null

    if (!this.shouldPlay) {
      this.stepTargets.forEach((step) => this.reveal(step, false))
      return
    }

    this.spend()
    // Left set (not cleared) so tests can tell whether this played vs. was never staged.
    this.element.dataset.outcomePlayed = ""
    this.element.classList.add(this.constructor.STAGED)
    this.stepTargets.forEach((step) => step.classList.add("outcome__step--waiting"))

    // Force a layout of the hidden state before the first step reveals, or beat one has nothing to animate from.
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

  // Idempotent: Esc, a click, and disconnect can all trigger this.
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

  // Once per tab (sessionStorage), same as impact_controller.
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
      // It plays again next time. Nothing depends on this.
    }
  }
}
