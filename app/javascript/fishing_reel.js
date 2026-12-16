// Stardew Valley's BobberBar rules: positions are in the game's 568-unit track and every constant is the
// game's own at fishing level 0, except SPEED_DIFFICULTY_MAX. app/models/fishing_reel.rb replays this tick
// for tick from the same seed to decide the catch, so any change here must be made there too.
export const TRACK = 568
export const BAR_HEIGHT = 136
export const TICK = 1000 / 60
const FISH_ROOM = 548
const FISH_MAX = 532
const SIZE_MS = 800
// Stardew lets difficulty up to 100 shorten the fish's acceleration; past 50 the fish crosses the track
// faster than the bar can follow.
const SPEED_DIFFICULTY_MAX = 50
const MOTIONS = { mixed: 0, dart: 1, smooth: 2, sinker: 3, floater: 4 }

// xorshift32; the seed is a non-zero unsigned 32-bit integer.
function seeded(seed) {
  let state = seed >>> 0
  return () => {
    state = (state ^ (state << 13)) >>> 0
    state = (state ^ (state >>> 17)) >>> 0
    state = (state ^ (state << 5)) >>> 0
    return state / 4294967296
  }
}

export function createReel({ difficulty, motion, seed }) {
  return {
    difficulty, motion: MOTIONS[motion] ?? 0, random: seeded(seed),
    barPos: TRACK - BAR_HEIGHT, barSpeed: 0,
    fishPos: 508, fishSpeed: 0, fishTarget: (100 - difficulty) / 100 * FISH_ROOM, fishAcceleration: 0,
    floaterSinker: 0, progress: 0.3, perfect: true, inBar: false, shrinks: 0, sizeTimer: SIZE_MS, ticks: 0
  }
}

// Plays one tick and returns "caught", "escaped" or null.
export function stepReel(g, holding) {
  const d = g.difficulty
  const random = g.random
  const between = (min, max) => min + Math.floor(random() * (max - min))
  g.ticks += 1

  if (random() < d * (g.motion === 2 ? 20 : 1) / 4000 && (g.motion !== 2 || g.fishTarget === -1)) {
    const below = FISH_ROOM - g.fishPos
    const above = g.fishPos
    const percent = Math.min(99, d + between(10, 45)) / 100
    g.fishTarget = g.fishPos + between(Math.floor(Math.min(-above, below)), Math.floor(below)) * percent
  }
  if (g.motion === 4) g.floaterSinker = Math.max(g.floaterSinker - 0.01, -1.5)
  if (g.motion === 3) g.floaterSinker = Math.min(g.floaterSinker + 0.01, 1.5)

  if (Math.abs(g.fishPos - g.fishTarget) > 3 && g.fishTarget !== -1) {
    g.fishAcceleration = (g.fishTarget - g.fishPos) / (between(10, 30) + (100 - Math.min(SPEED_DIFFICULTY_MAX, d)))
    g.fishSpeed += (g.fishAcceleration - g.fishSpeed) / 5
  } else if (g.motion !== 2 && random() < d / 2000) {
    g.fishTarget = g.fishPos + (random() < 0.5 ? between(-100, -51) : between(50, 101))
  } else {
    g.fishTarget = -1
  }
  if (g.motion === 1 && random() < d / 1000) {
    g.fishTarget = g.fishPos + (random() < 0.5 ? between(-100 - d * 2, -51) : between(50, 101 + d * 2))
  }
  g.fishTarget = Math.max(-1, Math.min(g.fishTarget, FISH_ROOM))
  g.fishPos = Math.min(FISH_MAX, Math.max(0, g.fishPos + g.fishSpeed + g.floaterSinker))

  let inBar = g.fishPos + 12 <= g.barPos - 32 + BAR_HEIGHT && g.fishPos - 16 >= g.barPos - 32
  if (g.fishPos >= FISH_ROOM - BAR_HEIGHT && g.barPos >= TRACK - BAR_HEIGHT - 4) inBar = true

  let gravity = holding ? -0.25 : 0.25
  if (holding && (g.barPos === 0 || g.barPos === TRACK - BAR_HEIGHT)) g.barSpeed = 0
  if (inBar) gravity *= 0.6
  g.barSpeed += gravity
  g.barPos += g.barSpeed
  if (g.barPos + BAR_HEIGHT > TRACK) {
    g.barPos = TRACK - BAR_HEIGHT
    g.barSpeed = -g.barSpeed * 2 / 3
  } else if (g.barPos < 0) {
    g.barPos = 0
    g.barSpeed = -g.barSpeed * 2 / 3
  }

  if (inBar) {
    g.progress += 0.002
  } else {
    g.perfect = false
    g.progress -= 0.003
    g.sizeTimer -= TICK
    if (g.sizeTimer <= 0) {
      g.shrinks += 1
      g.sizeTimer = SIZE_MS
    }
  }
  g.progress = Math.min(1, Math.max(0, g.progress))
  g.inBar = inBar

  if (g.progress >= 1) return "caught"
  if (g.progress <= 0) return "escaped"
  return null
}
