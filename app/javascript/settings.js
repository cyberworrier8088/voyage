// Shared keys so three different controllers agree on what "off" means.
// Everything defaults to on except sound — see DEFAULT_OFF.
export const SETTINGS = {
  hearth: "keep:hearth",
  typing: "keep:typing",
  transitions: "keep:transitions",
  sound: "keep:sound"
}

// Sound has no OS-level preference like reduced-motion does, and can play
// in a room with other people, so it defaults off.
const DEFAULT_OFF = new Set([ SETTINGS.sound ])

export const SETTINGS_CHANGED = "keep:settings-changed"

// localStorage throws rather than returning null when a browser has storage
// switched off, and none of this is worth breaking a page over.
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
    // no-op: choice just won't persist
  }
}

// Reflects the stored choice alone, not reduced-motion — a box that unticks
// itself from an OS setting would lie about what it does once that changes.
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
