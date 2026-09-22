import { SETTINGS, chosen } from "settings"

// Not enabled(), which also folds in reduced-motion: an explicit sound
// setting shouldn't be overridden by an inferred motion preference.
function wanted() {
  return chosen(SETTINGS.sound)
}

let context = null

function audio() {
  if (context) return context

  const Ctor = window.AudioContext || window.webkitAudioContext
  if (!Ctor) return null

  context = new Ctor()
  return context
}

const buffers = new Map()
const loading = new Map()

function load(ctx, name) {
  if (buffers.has(name)) return Promise.resolve(buffers.get(name))
  if (loading.has(name)) return loading.get(name)

  const url = document.querySelector(`meta[name="sound-${name}"]`)?.content
  if (!url) return Promise.resolve(null)

  const request = fetch(url)
    .then((response) => response.arrayBuffer())
    .then((bytes) => ctx.decodeAudioData(bytes))
    .then((buffer) => {
      buffers.set(name, buffer)
      return buffer
    })
    .catch(() => null)
    .finally(() => loading.delete(name))

  loading.set(name, request)
  return request
}

export function preload(...names) {
  if (!wanted()) return

  const ctx = audio()
  if (!ctx) return

  names.forEach((name) => load(ctx, name))
}

// A clip that isn't decoded yet is skipped, not queued: a late blip plays on the wrong letter.
function play(name, { volume = 1, rate = 1 } = {}) {
  if (!wanted()) return

  const ctx = audio()
  if (!ctx) return

  if (ctx.state === "suspended") ctx.resume()

  const buffer = buffers.get(name)
  if (!buffer) return load(ctx, name)

  const source = ctx.createBufferSource()
  const gain = ctx.createGain()

  source.buffer = buffer
  source.playbackRate.value = rate
  gain.gain.value = volume
  source.connect(gain).connect(ctx.destination)
  source.start()
  source.onended = () => {
    source.disconnect()
    gain.disconnect()
  }
}

export function press() {
  play("press", { volume: 0.35 })
}

// A speaker without a clip of their own gets the shared blip at a pitch hashed from their name.
export function voice(speaker = "", sample = null) {
  if (sample) return { sample, rate: 1 }

  let hash = 0
  for (const char of speaker) hash = (hash * 31 + char.charCodeAt(0)) >>> 0

  return { sample: "blip", rate: 0.85 + (hash % 40) / 100 }
}

export function blip({ sample, rate }) {
  play(sample, { volume: 0.5, rate: rate * (1 + (Math.random() - 0.5) * 0.06) })
}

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

  if (ctx.state === "suspended") ctx.resume()

  const notes = TIERS[tier] || TIERS[1]
  const start = ctx.currentTime

  notes.forEach((frequency, index) => {
    const oscillator = ctx.createOscillator()
    const gain = ctx.createGain()
    const at = start + index * STEP

    oscillator.type = "triangle"
    oscillator.frequency.value = frequency
    oscillator.detune.value = (Math.random() - 0.5) * 8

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
