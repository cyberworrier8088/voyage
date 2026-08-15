// A burst of shards thrown off something that just landed.
//
// DOM elements rather than a canvas, because the counts here are two dozen at a
// time for half a second, and at that size a canvas costs a context, a render
// loop and a resize observer to do what the compositor will do for free. The
// hearth uses a grid and its own loop because it runs continuously over
// thousands of cells; this does not, and copying that machinery here would be
// borrowing the cost without the reason.
//
// What *is* worth borrowing from `hearth_controller.js` is its physics, which
// is already tuned: angles over the upper half of the circle so a burst reads
// as something knocked loose rather than as a fountain, a little jitter so the
// spread is not a starburst, and lift that runs out so the shards fall back
// rather than flying away forever.
import { reducedMotion } from "settings"

// Shards, not circles. Nothing in this app is round, and one pill in a set of
// chamfered plates is what makes the whole set look accidental. A ring of
// dots would do the same thing to a burst. The cut corner is in the CSS.
const SHARD = "shard"
const FIELD = "spark-field"

// A first ship has to outrank a fifth, and it can only do that if the fifth is
// smaller. Distance is in pixels; the CSS reads both off custom properties.
const TIERS = {
  1: { count: 8, distance: 54 },
  2: { count: 14, distance: 84 },
  3: { count: 22, distance: 124 }
}

// Two bursts at once is a celebration; ten is a browser deciding this page is
// not worth compositing. The cap is on shards rather than on bursts because
// that is the number that actually costs something.
const BUDGET = 48

let live = 0

// The field is fixed to the viewport and lives on `<body>`, never inside the
// element it is thrown from. A plate is chamfered with `clip-path`, which
// clips *everything* the element paints, so a shard emitted inside a card
// would not be a shard that flies a short way. It would be one that is
// invisible the moment it crosses the card's own edge. Same trap as the focus
// ring and the notice dot.
function field() {
  let node = document.querySelector(`.${FIELD}`)
  if (node) return node

  node = document.createElement("div")
  node.className = FIELD
  // Decorative in the strictest sense: there is no state here that is not
  // already on the page in words. Nothing to announce, nothing to focus.
  node.setAttribute("aria-hidden", "true")
  document.body.appendChild(node)
  return node
}

// Which of the palette's meanings this burst carries. `brass` is coins and
// rank, `verdant` is a badge or an ability gained: the same two meanings those
// ramps have everywhere else in the app, so a burst is never the one place a
// colour means something new. No hex here: the class picks the token up.
const TONES = new Set([ "brass", "verdant" ])

export function burst(element, { tier = 1, tone = "brass" } = {}) {
  if (!element || reducedMotion()) return

  const { count, distance } = TIERS[tier] || TIERS[1]
  const toned = TONES.has(tone) ? `${SHARD}--${tone}` : `${SHARD}--brass`
  if (live + count > BUDGET) return

  const box = element.getBoundingClientRect()
  // Fired from the middle of whatever landed, so a wide button throws from its
  // centre rather than from a corner.
  const originX = box.left + box.width / 2
  const originY = box.top + box.height / 2
  const parent = field()

  for (let i = 0; i < count; i++) {
    // Evenly spaced so the ring is complete, then jittered by up to half a
    // slice so it is not a clock face. Rotated a quarter turn and biased
    // upward: things thrown off something get thrown *up*, and a burst with
    // as much going down as up reads as an explosion rather than a spray.
    const slice = (Math.PI * 2 * i) / count
    const angle = slice + (Math.random() - 0.5) * ((Math.PI * 2) / count)
    const lift = Math.sin(angle) < 0 ? 1 : 0.55

    const shard = document.createElement("span")
    shard.className = `${SHARD} ${toned}`
    shard.style.setProperty("--shard-x", `${Math.cos(angle) * distance * (0.6 + Math.random() * 0.6)}px`)
    shard.style.setProperty("--shard-y", `${Math.sin(angle) * distance * lift * (0.6 + Math.random() * 0.6)}px`)
    // A shard that tumbles reads as a chip of something; one that slides reads
    // as a UI element being animated.
    shard.style.setProperty("--shard-spin", `${(Math.random() - 0.5) * 220}deg`)
    shard.style.left = `${originX}px`
    shard.style.top = `${originY}px`

    live++
    // `animationend` alone would leak the whole budget on any browser that
    // drops the event, such as a background tab or a page hidden mid-burst. The
    // animation is under half a second, so a generous timeout costs nothing
    // and cannot strand the counter.
    const done = () => {
      if (!shard.isConnected) return

      shard.remove()
      live--
    }

    shard.addEventListener("animationend", done, { once: true })
    setTimeout(done, 2_000)
    parent.appendChild(shard)
  }
}
