import { reducedMotion } from "settings"

const SHARD = "shard"
const FIELD = "spark-field"

const TIERS = {
  1: { count: 8, distance: 54 },
  2: { count: 14, distance: 84 },
  3: { count: 22, distance: 124 }
}

const BUDGET = 48

let live = 0

function field() {
  let node = document.querySelector(`.${FIELD}`)
  if (node) return node

  node = document.createElement("div")
  node.className = FIELD
  node.setAttribute("aria-hidden", "true")
  document.body.appendChild(node)
  return node
}

const TONES = new Set([ "gold", "green" ])

export function burst(element, { tier = 1, tone = "gold" } = {}) {
  if (!element || reducedMotion()) return

  const { count, distance } = TIERS[tier] || TIERS[1]
  const toned = TONES.has(tone) ? `${SHARD}--${tone}` : `${SHARD}--gold`
  if (live + count > BUDGET) return

  const box = element.getBoundingClientRect()
  const originX = box.left + box.width / 2
  const originY = box.top + box.height / 2
  const parent = field()

  for (let i = 0; i < count; i++) {
    const slice = (Math.PI * 2 * i) / count
    const angle = slice + (Math.random() - 0.5) * ((Math.PI * 2) / count)
    const lift = Math.sin(angle) < 0 ? 1 : 0.55

    const shard = document.createElement("span")
    shard.className = `${SHARD} ${toned}`
    shard.style.setProperty("--shard-x", `${Math.cos(angle) * distance * (0.6 + Math.random() * 0.6)}px`)
    shard.style.setProperty("--shard-y", `${Math.sin(angle) * distance * lift * (0.6 + Math.random() * 0.6)}px`)
    shard.style.setProperty("--shard-spin", `${(Math.random() - 0.5) * 220}deg`)
    shard.style.left = `${originX}px`
    shard.style.top = `${originY}px`

    live++
    // Timeout backstop: a background/hidden tab can drop `animationend`,
    // which would leak the budget counter.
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
