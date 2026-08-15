import { Controller } from "@hotwired/stimulus"
import { strike } from "impact"
import { burst } from "sparks"
import { chime } from "sound"
import { reducedMotion } from "settings"

// The ship moment, dealt one beat at a time.
//
// Everything this sequences is already on the page and already correct. The
// controller's only power is to *hide* finished content for a moment and then
// let it back in, which is why every failure mode here (no JavaScript, a
// throw halfway through, reduced motion, a second visit in the same tab)
// lands on the same place: the whole panel, visible, right. Nothing is
// revealed that was not already rendered, and nothing is rendered that only
// this file knows.
//
//   <div data-controller="ceremony"
//        data-ceremony-tier-value="2"
//        data-ceremony-once-value="ceremony-12-88">
//     <div data-ceremony-target="step">…</div>
//
// The order of the beats is the template's, not this file's. A sequence that
// decided its own order would have to know what the beats mean.
export default class extends Controller {
  static targets = ["step"]
  // The one class this controller owns. Held here rather than as a Stimulus
  // `classes` value because the CSS that hides a waiting step is written
  // against this exact name and there is nothing for a call site to configure.
  static STAGED = "ceremony--staged"
  static values = {
    // 0 lands in silence. A rejection is staged like everything else and
    // punctuated like nothing: no freeze, no shards, no chime. See Ceremony.
    tier: { type: Number, default: 0 },
    once: String
  }

  // One beat is `--dur-travel`. The token and not a number picked here: the
  // whole app crosses a distance in 260ms, and a ceremony that ran on its own
  // clock would be the one thing on the site moving at a different speed.
  static BEAT = 260

  connect() {
    this.timers = []
    this.frame = null

    // Every reason not to play ends the same way: show everything, now, with
    // whatever is inside it started. Arming still happens, because a second visit in
    // the same tab should still see its numbers count, and under reduced
    // motion the controllers being armed decline to move on their own.
    if (!this.shouldPlay) {
      this.stepTargets.forEach((step) => this.reveal(step, false))
      return
    }

    this.spend()
    // Says out loud that this one played, and keeps saying it afterwards. A
    // panel that was never staged and one that has finished its sequence are
    // the same DOM, so without this there is no way to tell whether reduced
    // motion was honoured or whether the test simply arrived late. Same
    // reasoning as `data-tally-counting`, and left in place rather than
    // cleared, because the question it answers is asked at the end.
    this.element.dataset.ceremonyPlayed = ""
    this.element.classList.add(this.constructor.STAGED)
    this.stepTargets.forEach((step) => step.classList.add("ceremony__step--waiting"))

    // A frame first, so the browser lays the hidden state out before the first
    // step comes back. Otherwise beat one has nothing to animate from.
    this.frame = requestAnimationFrame(() => this.play())

    document.addEventListener("keydown", this.onKeydown)
    this.element.addEventListener("click", this.skip)
  }

  disconnect() {
    // Leaving mid-sequence must not leave half a panel behind in a cached
    // Turbo snapshot. Turbo caches the DOM as it stands.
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

    // One beat after the last one, the sequence is over: the staged class comes
    // off, the skip key goes away with it, and Esc stops meaning anything on
    // this panel. A ceremony that never admits it has finished leaves a page
    // where the escape key is quietly bound to nothing for the rest of the
    // visit.
    this.timers.push(
      setTimeout(() => this.finish(), this.stepTargets.length * this.constructor.BEAT)
    )
  }

  // A step arriving is also the moment anything inside it starts counting or
  // filling. `data-arm` is the convention: the element is fully rendered and
  // simply has no controller yet, so handing it its identifier is the whole of
  // starting it. See docs/game-feel.md.
  reveal(step, last) {
    step.classList.remove("ceremony__step--waiting")
    step.querySelectorAll("[data-arm]").forEach((element) => {
      element.dataset.controller = element.dataset.arm
      delete element.dataset.arm
    })

    // The last beat is the one that was worth waiting for, so it gets its own
    // punctuation rather than borrowing the opening's. Only when there was
    // something to punctuate.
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

  // Idempotent on purpose: Esc, a click and a disconnect can all arrive, and
  // any one of them is allowed to be the one that ends it.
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

  // Reduced motion means the sequence, not just the shake: a panel that deals
  // itself out over a second and a half is motion whether or not anything
  // slides. Somebody who has asked for less gets the finished panel.
  get shouldPlay() {
    return !reducedMotion() && this.stepTargets.length > 0 && !this.spent
  }

  // --- Once per tab --------------------------------------------------------
  //
  // Same rule and same storage as impact_controller: news the first time,
  // furniture the second. sessionStorage, so coming back tomorrow to read that
  // you were approved plays it again and hitting reload does not.

  get key() {
    return this.hasOnceValue ? `keep:ceremony:${this.onceValue}` : null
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
