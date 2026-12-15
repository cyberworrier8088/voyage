export const SETTINGS = {
  typing: "keep:typing",
  transitions: "keep:transitions",
  sound: "keep:sound",
  chest: "keep:chest",
  cursors: "keep:cursors",
  chat: "keep:map-chat",
  reduced: "keep:reduced-animation",
  lowWater: "keep:low-water-quality"
}

const OFF_BY_DEFAULT = [SETTINGS.sound, SETTINGS.reduced, SETTINGS.lowWater]

export const SETTINGS_CHANGED = "keep:settings-changed"

// localStorage throws rather than returning null when a browser has storage switched off.
export function read(key) {
  try {
    return window.localStorage.getItem(key)
  } catch {
    return null
  }
}

export function write(key, value) {
  try {
    window.localStorage.setItem(key, value)
  } catch {
  }
}

// Reflects the stored choice alone, not reduced-motion — a box that unticks itself would lie once that changes.
export function chosen(key) {
  const stored = read(key)
  if (stored === null) return !OFF_BY_DEFAULT.includes(key)

  return stored !== "off"
}

function syncReducedAnimation() {
  document.documentElement.toggleAttribute("data-reduced-animation", chosen(SETTINGS.reduced))
}

syncReducedAnimation()
window.addEventListener(SETTINGS_CHANGED, syncReducedAnimation)

const SLOW_FRAME_MS = 40
const SAMPLE_SIZE = 120
// Longer gaps are tab switches or one-off stalls, not the device's frame rate.
const MAX_GAP_MS = 250
let frameGaps = []
let lastFrame = null
let slowSamples = 0

// Called on every animation frame of a map loop. Two slow samples in a row switch low water quality on.
// A stored choice either way stops the sampling, so unticking the box keeps it off.
export function sampleFrame(now) {
  if (read(SETTINGS.lowWater) !== null) return
  if (document.hidden || !document.querySelector(".overview--art-ready")) {
    lastFrame = null
    return
  }

  if (lastFrame !== null && now - lastFrame < MAX_GAP_MS) frameGaps.push(now - lastFrame)
  lastFrame = now
  if (frameGaps.length < SAMPLE_SIZE) return

  const sorted = frameGaps.sort((a, b) => a - b)
  const median = sorted[Math.floor(sorted.length / 2)]
  frameGaps = []
  slowSamples = median > SLOW_FRAME_MS ? slowSamples + 1 : 0
  if (slowSamples >= 2) choose(SETTINGS.lowWater, true)
}

// reduced-motion always wins: a switch can take motion away, never force it on.
export function enabled(key) {
  return !reducedMotion() && chosen(key)
}

export function choose(key, on) {
  write(key, on ? "on" : "off")
  window.dispatchEvent(new CustomEvent(SETTINGS_CHANGED))
}

export const VOLUME = "keep:volume"

// 0 to 1. `keep:sound` stays the on/off flag so every chosen(SETTINGS.sound) check still holds;
// 0 turns it off, anything above turns it on.
export function volume() {
  if (!chosen(SETTINGS.sound)) return 0

  const stored = Number.parseFloat(read(VOLUME))
  if (Number.isNaN(stored)) return 1

  return Math.min(1, Math.max(0, stored))
}

export function setVolume(level) {
  const clamped = Math.min(1, Math.max(0, Number(level) || 0))
  write(VOLUME, String(clamped))
  choose(SETTINGS.sound, clamped > 0)
}

// The "Reduced animation" switch counts the same as the OS setting.
export function reducedMotion() {
  return chosen(SETTINGS.reduced) || (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ?? false)
}

export const THEME_CHANGED = "keep:theme-changed"
const DARK_QUERY = window.matchMedia?.("(prefers-color-scheme: dark)")

// <html data-theme> is set for an explicit choice; without it the OS setting applies.
export function darkTheme() {
  const theme = document.documentElement.dataset.theme
  if (theme) return theme === "dark"

  return DARK_QUERY?.matches ?? false
}

DARK_QUERY?.addEventListener("change", () => window.dispatchEvent(new CustomEvent(THEME_CHANGED)))
