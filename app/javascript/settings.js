export const SETTINGS = {
  typing: "keep:typing",
  transitions: "keep:transitions",
  sound: "keep:sound",
  chest: "keep:chest",
  cursors: "keep:cursors",
  sidebar: "keep:sidebar"
}

const DEFAULT_OFF = new Set([SETTINGS.sidebar])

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
  if (stored === null) return !DEFAULT_OFF.has(key)

  return stored !== "off"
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

export function reducedMotion() {
  return window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ?? false
}
