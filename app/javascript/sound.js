// Synthesized chime (no audio asset to fetch), used for confirmations only.
//
// Rules: muted by default (see DEFAULT_OFF in settings.js); never autoplay
// (context isn't constructed until a gesture); nothing is audible-only —
// every chime accompanies a change already shown on screen.
import { SETTINGS, chosen } from "settings"

// Not enabled(), which also folds in reduced-motion: an explicit sound
// setting shouldn't be overridden by an inferred motion preference.
function wanted() {
  return chosen(SETTINGS.sound)
}

// Built lazily on first chime: constructing an AudioContext without a user
// gesture starts it suspended (and warns) in most browsers.
let context = null

function audio() {
  if (context) return context

  const Ctor = window.AudioContext || window.webkitAudioContext
  if (!Ctor) return null

  context = new Ctor()
  return context
}

// Ascending run; tier controls how far it climbs so bigger events sound bigger.
const TIERS = {
  1: [ 523.25 ],
  2: [ 523.25, 659.25 ],
  3: [ 523.25, 659.25, 783.99 ]
}

const STEP = 0.075
const LENGTH = 0.22

export function chime(tier = 1) {
  if (!wanted()) return

  const ctx = audio()
  if (!ctx) return

  // A backgrounded tab can leave the context suspended; resume is a no-op if already running.
  if (ctx.state === "suspended") ctx.resume()

  const notes = TIERS[tier] || TIERS[1]
  const start = ctx.currentTime

  notes.forEach((frequency, index) => {
    const oscillator = ctx.createOscillator()
    const gain = ctx.createGain()
    const at = start + index * STEP

    // Triangle wave: sine reads as a test tone, square as a buzzer.
    oscillator.type = "triangle"
    oscillator.frequency.value = frequency
    // Slight random detune so identical pitches every time don't start
    // sounding like a notification beep.
    oscillator.detune.value = (Math.random() - 0.5) * 8

    // Fast attack, slow decay, never a hard stop — cutting off at a
    // non-zero sample produces an audible click.
    gain.gain.setValueAtTime(0, at)
    gain.gain.linearRampToValueAtTime(0.09, at + 0.012)
    gain.gain.exponentialRampToValueAtTime(0.0001, at + LENGTH)

    oscillator.connect(gain).connect(ctx.destination)
    oscillator.start(at)
    oscillator.stop(at + LENGTH)
    oscillator.onended = () => {
      oscillator.disconnect()
      gain.disconnect()
    }
  })
}
