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

const LOOP_OVERLAP = 3
const LOOK_AHEAD = 5
const beds = new Map()

// Each pass is started before the previous one ends and the two overlap, so the loop point is
// crossfaded instead of cut.
function schedulePass(ctx, bed, buffer, at, first) {
  const overlap = Math.min(LOOP_OVERLAP, buffer.duration / 4)
  const end = at + buffer.duration
  const source = ctx.createBufferSource()
  const envelope = ctx.createGain()

  source.buffer = buffer
  envelope.gain.setValueAtTime(first ? 1 : 0, at)
  if (!first) envelope.gain.linearRampToValueAtTime(1, at + overlap)
  envelope.gain.setValueAtTime(1, end - overlap)
  envelope.gain.linearRampToValueAtTime(0, end)
  source.connect(envelope).connect(bed.gain)
  source.start(at)
  bed.sources.add(source)
  source.onended = () => {
    bed.sources.delete(source)
    source.disconnect()
    envelope.disconnect()
  }

  const next = end - overlap
  bed.timer = setTimeout(() => schedulePass(ctx, bed, buffer, next, false),
    Math.max(0, (next - ctx.currentTime - LOOK_AHEAD) * 1000))
}

function stopBed(bed) {
  clearTimeout(bed.timer)
  clearTimeout(bed.stopping)
  bed.sources.forEach((source) => {
    try { source.stop() } catch {}
    source.disconnect()
  })
  bed.sources.clear()
  bed.gain.disconnect()
  if (beds.get(bed.name) === bed) beds.delete(bed.name)
  if (ambient === bed) ambient = null
}

function fadeOut(bed, seconds = AMBIENCE_FADE) {
  if (bed.stopping) return

  ramp(bed.gain, 0, seconds)
  bed.stopping = setTimeout(() => stopBed(bed), seconds * 1000)
}

// A looping bed under a scene. Switching beds crossfades the old one out under the new one; asking
// for a bed that is playing or still fading out brings it back up in place instead of restarting it.
export function ambience(name, { level = 0.8 } = {}) {
  if (!wanted()) return

  const ctx = audio()
  if (!ctx) return

  if (ambient && ambient.name !== name) fadeOut(ambient)

  const existing = beds.get(name)
  if (existing) {
    clearTimeout(existing.stopping)
    existing.stopping = null
    ambient = existing
    ramp(existing.gain, level, AMBIENCE_FADE)
    return
  }

  const gain = ctx.createGain()
  gain.gain.value = 0
  gain.connect(master)
  const bed = { name, gain, sources: new Set(), timer: null, stopping: null }
  beds.set(name, bed)
  ambient = bed

  load(ctx, name).then((buffer) => {
    if (!buffer || beds.get(name) !== bed) return

    schedulePass(ctx, bed, buffer, ctx.currentTime, true)
    if (!bed.stopping) ramp(gain, level, AMBIENCE_FADE)
  })

  resumeOnGesture(ctx)
}

export function hush(seconds = AMBIENCE_FADE) {
  if (ambient) ramp(ambient.gain, 0, seconds)
}

export function silence({ fade = false } = {}) {
  if (fade) {
    if (ambient) fadeOut(ambient)
    return
  }

  beds.forEach(stopBed)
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
