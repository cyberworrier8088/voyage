import { Controller } from "@hotwired/stimulus"
import { strike, clear } from "impact"
import { burst } from "sparks"
import { chime } from "sound"

// One declaration for "this landed": the freeze, the shake, the shards and the
// chime, in that order and on the same clock.
//
// Three modules and one controller rather than three controllers, because the
// three are never wanted separately. A shake with no shards is a bug report; a
// chime with no shake is a notification. Splitting them would mean every call
// site remembering all three, which is how the ninth one ends up remembering
// two.
//
//   <div data-controller="impact" data-impact-tier-value="3" data-impact-on-connect-value="true">
//   <button data-controller="impact" data-action="impact#land">
//
// Nothing here carries information. Every element that lands has already said
// in words what happened, whether a status badge, a heading or a number, so a browser
// that never runs this shows the same page, minus the punctuation.
export default class extends Controller {
  static values = {
    // 1 an ordinary act, 2 a ship, 3 a verdict or a rank. Escalation is the
    // caller's to decide, never this controller's: a fifth ship reading as
    // loudly as the first is what makes the first mean nothing.
    tier: { type: Number, default: 1 },
    // For the case where the moment already happened and the page is arriving
    // after the fact: a verdict you are reading for the first time. Off by
    // default, or every card carrying this would fire on every page load.
    onConnect: { type: Boolean, default: false },
    // Once per element per browser, keyed in sessionStorage. A verdict is news
    // the first time you open it and furniture every time after; a page that
    // throws a party on every refresh is a page you stop refreshing.
    once: String
  }

  connect() {
    if (this.onConnectValue) this.land()
  }

  disconnect() {
    clear(this.element)
  }

  land() {
    if (this.spent) return

    this.spend()
    strike(this.element, { tier: this.tierValue })
    burst(this.element, { tier: this.tierValue })
    chime(this.tierValue)
  }

  // --- Spending it once ----------------------------------------------------
  //
  // sessionStorage rather than localStorage: "you have already seen this"
  // should not outlive the tab. Coming back tomorrow to the news that your
  // submission was approved is worth a second celebration; hitting reload
  // twelve seconds later is not.

  get key() {
    return this.hasOnceValue ? `keep:landed:${this.onceValue}` : null
  }

  get spent() {
    if (!this.key) return false

    try {
      return window.sessionStorage.getItem(this.key) !== null
    } catch {
      // Storage switched off. Celebrate every time rather than never: the
      // failure mode of this check is the whole feature.
      return false
    }
  }

  spend() {
    if (!this.key) return

    try {
      window.sessionStorage.setItem(this.key, "1")
    } catch {
      // It will land again next time. Nothing depends on this.
    }
  }
}
