import { Controller } from "@hotwired/stimulus"
import { strike } from "impact"
import { burst } from "sparks"
import { chime } from "sound"

// The ability point-buy. Keeps a running count of what is left in the pool,
// drives the +/- keys, and holds the form shut until the pool is empty.
//
// The inputs are ordinary number fields, so this is an improvement on a form
// that already works rather than the form itself: with the controller dead, you
// type the numbers and the server tells you if they do not add up. That is the
// same check that runs anyway — `User#abilities_spend_the_whole_pool` — because
// a counter in a browser is a courtesy, not a rule.
export default class extends Controller {
  static targets = ["input", "remaining", "submit", "up", "down"]
  static values = { pool: Number, min: Number, max: Number }

  connect() {
    // Whatever the pool is at on arrival is the starting position, not an
    // event. Somebody coming back to a finished sheet has not just finished it.
    this.settled = null
    this.recount()
  }

  // `event.params.key` comes off `data-points-key-param` on the button, which
  // is what ties a key to the field beside it without either knowing its index.
  step(event, by) {
    const input = this.inputFor(event.params.key)
    if (!input) return

    input.value = this.clamp(this.read(input) + by)
    this.recount()
  }

  increment(event) {
    this.step(event, 1)
  }

  decrement(event) {
    this.step(event, -1)
  }

  recount() {
    const spent = this.inputTargets.reduce((total, input) => total + this.read(input), 0)
    const left = this.poolValue - spent

    this.remainingTarget.textContent = left
    // Announced rather than only recoloured: someone spending these with a
    // screen reader needs the count, not the styling.
    this.remainingTarget.closest("[role=status]")?.setAttribute("aria-label", `${left} points left to spend`)
    this.element.classList.toggle("points--overspent", left < 0)
    this.element.classList.toggle("points--done", left === 0)

    this.upTargets.forEach((key) => {
      key.disabled = left <= 0 || this.valueFor(key) >= this.maxValue
    })
    this.downTargets.forEach((key) => {
      key.disabled = this.valueFor(key) <= this.minValue
    })

    if (this.hasSubmitTarget) this.submitTarget.disabled = left !== 0

    this.land(left === 0)
  }

  // The pool reaching exactly zero is the one moment in the whole way in where
  // somebody finishes something, and until now it passed in silence: the
  // counter changed colour and the submit key stopped being disabled.
  //
  // Tier 1, and it fires on the *transition* rather than on the state, so
  // taking a point back off and putting it on again does not throw a second
  // party. Every ability is worth the same, so nothing here escalates.
  land(done) {
    const was = this.settled
    this.settled = done

    if (!done || was !== false) return

    strike(this.remainingTarget, { tier: 1 })
    burst(this.remainingTarget, { tier: 1 })
    chime(1)
  }

  // --- Reading the fields --------------------------------------------------

  inputFor(key) {
    return this.inputTargets.find((input) => input.dataset.ability === key)
  }

  valueFor(key) {
    const input = this.inputFor(key.dataset.pointsKeyParam)
    return input ? this.read(input) : 0
  }

  read(input) {
    const value = parseInt(input.value, 10)
    return Number.isNaN(value) ? 0 : value
  }

  clamp(value) {
    return Math.min(this.maxValue, Math.max(this.minValue, value))
  }
}
