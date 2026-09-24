import { SETTINGS, SETTINGS_CHANGED, chosen, volume } from "settings"

// Not enabled(), which also folds in reduced-motion: an explicit sound
// setting shouldn't be overridden by an inferred motion preference.
function wanted() {
  return chosen(SETTINGS.sound)
}

let context = null
let master = null

function audio() {
  if (context) return context

  const Ctor = window.AudioContext || window.webkitAudioContext
  if (!Ctor) return null

  context = new Ctor()
  master = context.createGain()
  master.gain.value = volume()
  master.connect(context.destination)
  return context
}

window.addEventListener(SETTINGS_CHANGED, () => {
  if (master) master.gain.value = volume()
})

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
function play(name, { level = 1, rate = 1 } = {}) {
  if (!wanted()) return

  const ctx = audio()
  if (!ctx) return

  // A source started on a suspended context is queued, and every queued one fires at once on resume.
  if (ctx.state !== "running") return ctx.resume()

  const buffer = buffers.get(name)
  if (!buffer) return load(ctx, name)

  const source = ctx.createBufferSource()
  const gain = ctx.createGain()

  source.buffer = buffer
  source.playbackRate.value = rate
  gain.gain.value = level
  source.connect(gain).connect(master)
  source.start()
  source.onended = () => {
    source.disconnect()
    gain.disconnect()
  }
}

export function press() {
  play("press", { level: 0.35 })
}

const AMBIENCE_FADE = 1.5
let ambient = null
let resuming = false

// A context created before any gesture stays suspended until one; play() resumes on its own calls,
// a bed started on connect needs the next pointer or key press.
function resumeOnGesture(ctx) {
  if (resuming || ctx.state !== "suspended") return

  resuming = true
  const resume = () => {
    resuming = false
    window.removeEventListener("pointerdown", resume)
    window.removeEventListener("keydown", resume)
    ctx.resume()
  }
  window.addEventListener("pointerdown", resume)
  window.addEventListener("keydown", resume)
}

function ramp(gain, to, seconds) {
  const now = audio().currentTime
  gain.gain.cancelScheduledValues(now)
  gain.gain.setValueAtTime(gain.gain.value, now)
  gain.gain.linearRampToValueAtTime(to, now + seconds)
}

// A looping bed under a scene. Asking for the bed already playing, or fading out, brings it back up
// in place, so a Turbo visit between two scenes sharing one does not restart it.
export function ambience(name, { level = 0.8 } = {}) {
  if (!wanted()) return

  if (ambient?.name === name) {
    clearTimeout(ambient.stopping)
    ambient.stopping = null
    ramp(ambient.gain, level, AMBIENCE_FADE)
    return
  }

  const ctx = audio()
  if (!ctx) return

  silence()
  const gain = ctx.createGain()
  gain.gain.value = 0
  gain.connect(master)
  const bed = { name, gain, source: null, stopping: null }
  ambient = bed

  load(ctx, name).then((buffer) => {
    if (!buffer || ambient !== bed) return

    const source = ctx.createBufferSource()
    source.buffer = buffer
    source.loop = true
    source.connect(gain)
    source.start()
    bed.source = source
    ramp(gain, level, AMBIENCE_FADE)
  })

  resumeOnGesture(ctx)
}

export function hush(seconds = AMBIENCE_FADE) {
  if (ambient) ramp(ambient.gain, 0, seconds)
}

export function silence({ fade = false } = {}) {
  if (!ambient) return

  if (fade) {
    if (ambient.stopping) return

    hush()
    ambient.stopping = setTimeout(silence, AMBIENCE_FADE * 1000)
    return
  }

  const { source, gain, stopping } = ambient
  ambient = null
  clearTimeout(stopping)
  try { source?.stop() } catch {}
  source?.disconnect()
  gain.disconnect()
}

// A speaker without a clip of their own gets the shared blip at a pitch hashed from their name.
export function voice(speaker = "", sample = null) {
  if (sample) return { sample, rate: 1 }

  let hash = 0
  for (const char of speaker) hash = (hash * 31 + char.charCodeAt(0)) >>> 0

  return { sample: "blip", rate: 0.85 + (hash % 40) / 100 }
}

export function blip({ sample, rate }) {
  play(sample, { level: 0.5, rate: rate * (1 + (Math.random() - 0.5) * 0.06) })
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

    oscillator.connect(gain).connect(master)
    oscillator.start(at)
    oscillator.stop(at + LENGTH)
    oscillator.onended = () => {
      oscillator.disconnect()
      gain.disconnect()
    }
  })
}
