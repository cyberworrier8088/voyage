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

const INTERACTIONS = [ "pointerdown", "keydown", "touchstart" ]
const queued = new Set()
let interacted = false

function loadQueued() {
  interacted = true
  INTERACTIONS.forEach((type) => window.removeEventListener(type, loadQueued, true))
  preload(...queued)
  queued.clear()
}

INTERACTIONS.forEach((type) => window.addEventListener(type, loadQueued, { capture: true, passive: true }))

// Clips wait for the first interaction so they don't compete with the page's own first load.
export function preload(...names) {
  if (!wanted()) return
  if (!interacted) return names.forEach((name) => queued.add(name))

  const ctx = audio()
  if (ctx) names.forEach((name) => load(ctx, name))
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

  start(ctx, buffer, { level, rate })
}

function start(ctx, buffer, { level = 1, rate = 1 }) {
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

// Unlike play(), a clip not yet decoded is waited for: a cheer a moment late is still a cheer.
export function yippee() {
  if (!wanted()) return

  const ctx = audio()
  if (!ctx) return

  if (ctx.state !== "running") ctx.resume()
  load(ctx, "yippee").then((buffer) => buffer && start(ctx, buffer, { level: 0.7 }))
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

  resumeOnGesture(ctx)

  // A bed can't be heard before the first gesture, so its download waits for one.
  running(ctx).then(() => beds.get(name) === bed && load(ctx, name)).then((buffer) => {
    if (!buffer || beds.get(name) !== bed) return

    schedulePass(ctx, bed, buffer, ctx.currentTime, true)
    if (!bed.stopping) ramp(gain, level, AMBIENCE_FADE)
  })
}

function running(ctx) {
  if (ctx.state === "running") return Promise.resolve()

  return new Promise((resolve) => {
    const check = () => {
      if (ctx.state !== "running") return
      ctx.removeEventListener("statechange", check)
      resolve()
    }
    ctx.addEventListener("statechange", check)
  })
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

const noises = new Map()

// The buffer is generated with extra samples whose tail is crossfaded into its head, so looping it doesn't click.
function noise(ctx, kind) {
  if (noises.has(kind)) return noises.get(kind)

  const length = ctx.sampleRate * 6
  const fade = ctx.sampleRate / 2
  const raw = new Float32Array(length + fade)
  let last = 0
  for (let i = 0; i < raw.length; i++) {
    const white = Math.random() * 2 - 1
    last = kind === "brown" ? (last + 0.02 * white) / 1.02 : white
    raw[i] = kind === "brown" ? last * 3.5 : white
  }

  const buffer = ctx.createBuffer(1, length, ctx.sampleRate)
  const data = buffer.getChannelData(0)
  for (let i = 0; i < length; i++) {
    data[i] = i < fade ? raw[i] * (i / fade) + raw[length + i] * (1 - i / fade) : raw[i]
  }
  noises.set(kind, buffer)
  return buffer
}

function noiseLayer(ctx, out, { kind = "white", type, frequency, q = 0.7, level, sway = 0 }) {
  const source = ctx.createBufferSource()
  source.buffer = noise(ctx, kind)
  source.loop = true

  const filter = ctx.createBiquadFilter()
  filter.type = type
  filter.frequency.value = frequency
  filter.Q.value = q

  const gain = ctx.createGain()
  gain.gain.value = level
  source.connect(filter).connect(gain).connect(out)
  source.start(0, Math.random() * 4)

  const nodes = [ source, filter, gain ]
  if (sway) {
    const lfo = ctx.createOscillator()
    const depth = ctx.createGain()
    lfo.frequency.value = 0.05 + Math.random() * 0.08
    depth.gain.value = level * sway
    lfo.connect(depth).connect(gain.gain)
    lfo.start()
    nodes.push(lfo, depth)
  }
  return nodes
}

const RAIN = [
  { type: "bandpass", frequency: 2500, q: 0.4, level: 0.23 },
  { kind: "brown", type: "lowpass", frequency: 600, level: 0.3 }
]
const WIND = (level) => ({ kind: "brown", type: "bandpass", frequency: 380, q: 0.6, level, sway: 0.8 })

const WEATHER_SOUNDS = {
  cloudy: [ WIND(0.3) ],
  rain: RAIN,
  storm: [ ...RAIN.map((layer) => ({ ...layer, level: layer.level * 1.4 })), WIND(0.4) ],
  snow: [ { ...WIND(0.28), frequency: 700 } ]
}

let weatherBed = null

// A weather bed plays on top of the scene's ambience bed. The same kind asked again is left playing.
export function weather(kind) {
  const playing = wanted() && WEATHER_SOUNDS[kind] ? kind : null
  if (weatherBed?.kind === playing) return

  if (weatherBed) {
    const bed = weatherBed
    ramp(bed.gain, 0, AMBIENCE_FADE)
    setTimeout(() => {
      bed.nodes.forEach((node) => {
        try { node.stop?.() } catch {}
        node.disconnect()
      })
      bed.gain.disconnect()
    }, AMBIENCE_FADE * 1000)
    weatherBed = null
  }
  if (!playing) return

  const ctx = audio()
  if (!ctx) return

  const gain = ctx.createGain()
  gain.gain.value = 0
  gain.connect(master)
  const nodes = WEATHER_SOUNDS[playing].flatMap((layer) => noiseLayer(ctx, gain, layer))
  weatherBed = { kind: playing, gain, nodes }
  ramp(gain, 1, AMBIENCE_FADE * 2)
  resumeOnGesture(ctx)
}

// distance is 0 (overhead) to 1 (far off): far thunder is quieter, lower and slower.
export function thunder(distance = 0.5) {
  if (!wanted() || !context || context.state !== "running") return

  const ctx = context
  const at = ctx.currentTime
  const length = 2.5 + distance * 2.5
  const source = ctx.createBufferSource()
  source.buffer = noise(ctx, "brown")
  const filter = ctx.createBiquadFilter()
  filter.type = "lowpass"
  filter.frequency.setValueAtTime(900 - distance * 600, at)
  filter.frequency.exponentialRampToValueAtTime(90, at + length)
  const gain = ctx.createGain()
  gain.gain.setValueAtTime(0.0001, at)
  gain.gain.exponentialRampToValueAtTime(0.9 - distance * 0.55, at + 0.08 + distance * 0.4)
  gain.gain.exponentialRampToValueAtTime(0.0001, at + length)

  source.connect(filter).connect(gain).connect(master)
  source.start(at, Math.random() * 3)
  source.stop(at + length)
  source.onended = () => {
    source.disconnect()
    filter.disconnect()
    gain.disconnect()
  }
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
