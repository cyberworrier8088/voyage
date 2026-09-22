export const SETTINGS = {
  typing: "keep:typing",
  transitions: "keep:transitions",
  sound: "keep:sound",
  chest: "keep:chest",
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

export function reducedMotion() {
  return window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ?? false
}
