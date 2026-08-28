// Hitstop (freeze) then shake, in sequence — the freeze sells the impact;
// without it the shake reads as a glitch instead of a hit landing.
// Shared across controllers (ship button, verdict, coins page) so shakes
// stay consistent rather than each controller tuning its own.
import { reducedMotion } from "settings"

// Both disabled under reduced motion: a strike is pure punctuation on a
// state change already rendered elsewhere, so no information is lost.
const HITSTOP = "hitstop"
const SHAKE = "shake"
const HARD = "shake--hard"

// Reading offsetWidth forces a layout flush between remove/add, so the
// browser treats this as a fresh animation instead of a no-op toggle.
function restart(element, ...classes) {
  element.classList.remove(...classes)
  void element.offsetWidth
  element.classList.add(...classes)
}

// tier: 1 = ordinary act, 2 = ship, 3 = verdict/rank. The caller decides the
// tier; nothing here escalates automatically.
export function strike(element, { tier = 1 } = {}) {
  if (!element || reducedMotion()) return

  const classes = tier >= 2 ? [ SHAKE, HARD ] : [ SHAKE ]

  restart(element, HITSTOP)

  // Waits for hitstop's animationend (not a hardcoded delay, and not just
  // the first animationend) so the shake starts exactly when the freeze
  // ends, in sync with --dur-tap in the stylesheet.
  const onEnd = (event) => {
    if (event.animationName !== HITSTOP) return

    element.removeEventListener("animationend", onEnd)
    restart(element, ...classes)
  }

  element.addEventListener("animationend", onEnd)
}

// Called on disconnect so a reused element doesn't carry a spent animation
// into its next render.
export function clear(element) {
  element?.classList.remove(HITSTOP, SHAKE, HARD)
}
