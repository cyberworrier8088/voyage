// The flourishes a visitor can switch off. Shared, because three controllers
// read these and a preference that means "off" to one and "on" to another is
// worse than no preference at all.
//
// Every switch defaults to on: the point of the place is that it feels like a
// game, so going quiet is something you ask for.
export const SETTINGS = {
  hearth: "keep:hearth",
  typing: "keep:typing",
  transitions: "keep:transitions"
}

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
    // The choice just will not persist.
  }
}

// What the checkbox shows: the stored choice alone. A box that unticks itself
// because of an OS setting lies about what it will do when that setting changes
// back.
export function chosen(key) {
  return read(key) !== "off"
}

// What a controller acts on. The system preference wins outright — a switch can
// take motion away on top of it, never force it on.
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
