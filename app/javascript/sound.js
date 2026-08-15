// The one noise this app makes, synthesized rather than sampled.
//
// Three oscillators and a gain envelope weigh nothing, load instantly and
// cannot be a request that fails. A sampled chime would be the first external
// asset in the project and the first thing on the page that has to be fetched
// before it can be heard — for a sound that lasts a third of a second.
//
// --- The rules this obeys, none of which are stylistic -------------------
//
//   Muted by default. See DEFAULT_OFF in settings.js.
//   Never autoplay: the context is not even constructed until a gesture.
//   No state is audible-only. Everything that chimes has already changed on
//   screen in words — this is punctuation on a sentence that is already there.
import { SETTINGS, chosen } from "settings"

// Deliberately not `enabled()`, which folds in the reduced-motion preference.
// Reduced motion is a statement about movement, and somebody who has gone into
// the settings panel and switched sound on has said something more specific
// than that. Overriding an explicit choice with an inferred one is how a
// setting stops being believed.
function wanted() {
  return chosen(SETTINGS.sound)
}

// One context for the page, built on the first chime and never before it.
// Constructing an AudioContext without a gesture gets it born suspended in
// every browser and warns in the console in some of them.
let context = null

function audio() {
  if (context) return context

  const Ctor = window.AudioContext || window.webkitAudioContext
  if (!Ctor) return null

  context = new Ctor()
  return context
}

// Ascending, because a run that climbs reads as accumulation and the same
// three notes descending read as a dismissal. Tier decides how far it climbs,
// so a verdict is audibly a bigger thing than a saved draft rather than the
// same sound played twice.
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

  // A tab backgrounded mid-run leaves the context suspended; resuming inside a
  // gesture is allowed and costs nothing when it is already running.
  if (ctx.state === "suspended") ctx.resume()

  const notes = TIERS[tier] || TIERS[1]
  const start = ctx.currentTime

  notes.forEach((frequency, index) => {
    const oscillator = ctx.createOscillator()
    const gain = ctx.createGain()
    const at = start + index * STEP

    // Triangle rather than sine: a sine is a test tone, and a square at this
    // length is a buzzer. A triangle has enough harmonic in it to read as an
    // instrument without reading as an alarm.
    oscillator.type = "triangle"
    oscillator.frequency.value = frequency
    // The same three notes at the same three pitches every time is what makes
    // a sound effect start to sound like a notification. A few cents either
    // way is under conscious notice and is the whole difference between a
    // chime and a beep.
    oscillator.detune.value = (Math.random() - 0.5) * 8

    // Attack fast, decay slow, and never a hard stop: cutting a waveform off
    // at a non-zero sample is a click, and a click at the end of a celebration
    // is the only part anyone will remember.
    gain.gain.setValueAtTime(0, at)
    gain.gain.linearRampToValueAtTime(0.09, at + 0.012)
    gain.gain.exponentialRampToValueAtTime(0.0001, at + LENGTH)

    oscillator.connect(gain).connect(ctx.destination)
    oscillator.start(at)
    // Released rather than left around: an oscillator that has stopped is
    // still a node until it is dropped, and this runs on every ship.
    oscillator.stop(at + LENGTH)
    oscillator.onended = () => {
      oscillator.disconnect()
      gain.disconnect()
    }
  })
}
