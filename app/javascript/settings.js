// The flourishes a visitor can switch off. Shared, because three controllers
// read these and a preference that means "off" to one and "on" to another is
// worse than no preference at all.
//
// Every switch defaults to on: the point of the place is that it feels like a
// game, so going quiet is something you ask for.
//
// Sound is the one exception, and it is not a close call — see DEFAULT_OFF.
export const SETTINGS = {
  hearth: "keep:hearth",
  typing: "keep:typing",
  transitions: "keep:transitions",
  sound: "keep:sound"
}

// A page that makes noise nobody asked for is the oldest bad manner on the web.
// Motion a visitor did not ask for is at worst distracting and is governed by a
// system preference they have already had the chance to set; audio has no such
// preference, arrives in a room with other people in it, and cannot be taken
// back once it has played. So this one starts silent and stays silent until it
// is switched on by hand.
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
    // The choice just will not persist.
  }
}

// What the checkbox shows: the stored choice alone. A box that unticks itself
// because of an OS setting lies about what it will do when that setting changes
// back.
export function chosen(key) {
  const stored = read(key)
  // Never chosen either way: whatever this key's default is. Stored, and the
  // stored answer wins, including when it disagrees with the default.
  if (stored === null) return !DEFAULT_OFF.has(key)

  return stored !== "off"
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
