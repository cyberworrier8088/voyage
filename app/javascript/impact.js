import { reducedMotion } from "settings"

// Disabled under reduced motion: a strike is pure punctuation on a state change
// already shown elsewhere, so no information is lost.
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

export function strike(element, { tier = 1 } = {}) {
  if (!element || reducedMotion()) return

  const classes = tier >= 2 ? [ SHAKE, HARD ] : [ SHAKE ]

  restart(element, HITSTOP)

  const onEnd = (event) => {
    if (event.animationName !== HITSTOP) return

    element.removeEventListener("animationend", onEnd)
    restart(element, ...classes)
  }

  element.addEventListener("animationend", onEnd)
}

export function clear(element) {
  element?.classList.remove(HITSTOP, SHAKE, HARD)
}
