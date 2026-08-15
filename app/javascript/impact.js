// Hitstop and shake: the two halves of something landing.
//
// A game does not play a hit and a reaction at the same time. It stops — for a
// frame or three, everything freezes — and *then* the reaction plays. The
// freeze is what makes the blow read as having weight, because it is the one
// moment the screen admits something happened. Take it out and the same shake
// reads as a glitch.
//
// Shared rather than owned by one controller, for the same reason `settings.js`
// is: the ship button, the verdict and the ability sheet all strike, and three
// slightly different shakes is exactly the inconsistency `docs/game-feel.md`
// says the eye notices.
import { reducedMotion } from "settings"

// Both come off under reduced motion, and nothing else does: a strike signals
// nothing on its own. It is the punctuation on a state change that has already
// been rendered — a status badge that has already flipped, a number that has
// already been written. There is no information here to preserve.
const HITSTOP = "hitstop"
const SHAKE = "shake"
const HARD = "shake--hard"

// Removing a class and adding it again in the same frame is not a restart: the
// browser never lays out the intermediate state, so the two cancel and the
// animation carries on from where it was. Reading a layout property in between
// is what forces the frame boundary. It is the standard trick and it looks
// exactly like a line somebody deleted by accident, hence the comment.
function restart(element, ...classes) {
  element.classList.remove(...classes)
  void element.offsetWidth
  element.classList.add(...classes)
}

// Tier 1 is an ordinary act — a point spent, a draft saved. Tier 2 is a ship.
// Tier 3 is a verdict or a rank. A first ship has to outrank a fifth, and the
// only way that is true is if the fifth is quieter, so nothing here escalates
// on its own: the caller decides what this moment was worth.
export function strike(element, { tier = 1 } = {}) {
  if (!element || reducedMotion()) return

  const classes = tier >= 2 ? [ SHAKE, HARD ] : [ SHAKE ]

  restart(element, HITSTOP)

  // The freeze runs first and the shake follows it, rather than both starting
  // together with the shake delayed: `--dur-tap` is spelled once, in the
  // stylesheet, and a hardcoded 100 here would drift the first time somebody
  // retunes the clock.
  //
  // Named rather than taking the first `animationend` that arrives. Most of
  // what gets struck is a panel or a card, and those carry `.reveal`, whose
  // entrance finishes at some unrelated moment and would otherwise fire the
  // shake early — on a page load, before the thing being celebrated has even
  // finished arriving.
  const onEnd = (event) => {
    if (event.animationName !== HITSTOP) return

    element.removeEventListener("animationend", onEnd)
    restart(element, ...classes)
  }

  element.addEventListener("animationend", onEnd)
}

// Clean up after a strike so a card that is about to be reused does not carry
// a spent animation into its next life. Called on disconnect; not needed by
// anything that renders once and is thrown away.
export function clear(element) {
  element?.classList.remove(HITSTOP, SHAKE, HARD)
}
