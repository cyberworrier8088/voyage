import { Controller } from "@hotwired/stimulus"

// Stardew Valley's FishingRod and BobberBar rules: positions are in the game's 568-unit track, every
// constant below is the game's own at fishing level 0, and the reel-in runs at its 60 ticks a second.
const TRACK = 568
const FISH_ROOM = 548
const FISH_MAX = 532
const BAR_HEIGHT = 136
const TICK = 1000 / 60
const MOTIONS = { mixed: 0, dart: 1, smooth: 2, sinker: 3, floater: 4 }
const NIBBLE_MS = 800
const SIZE_MS = 800
const SHAKE_MS = 500
const PERFECT_MS = 1500

// Map units, matching public/map3/fishing-islet.svg.
const ROD_TIP = [195.6, 1053]
const CAST_DIRECTION = [-0.39, 0.92]
const TILE = 18
// Where the status and catch card rest between casts: open water just past the jetty tip.
const REST = [ROD_TIP[0] + CAST_DIRECTION[0] * TILE * 2.5, ROD_TIP[1] + CAST_DIRECTION[1] * TILE * 2.5]

const between = (min, max) => min + Math.floor(Math.random() * (max - min))

export default class extends Controller {
  static targets = ["stage", "status", "power", "powerFill", "alert", "marker", "result", "resultFish", "resultName",
    "resultWeight", "resultTags", "reel", "reelBody", "track", "bar", "fish", "progress", "handle", "perfect",
    "water", "line", "bobber", "records", "caught"]
  static values = { castUrl: String, reelUrl: String }

  connect() {
    const region = this.element.dataset.exploreRegion
    if (region) this.depth({ detail: { region } })
  }

  disconnect() {
    this.stop()
  }

  depth({ detail: { region } }) {
    const active = region === "fishing"
    if (active === this.active) return
    this.active = active
    this.holding = false
    this.idle()
  }

  ignore(event) {
    event.preventDefault()
  }

  keyPress(event) {
    if (!this.spaceKey(event)) return
    event.preventDefault()
    if (!event.repeat) this.press()
  }

  keyRelease(event) {
    if (!this.spaceKey(event)) return
    event.preventDefault()
    this.release()
  }

  spaceKey(event) {
    if (!this.active || event.key !== " ") return false
    return event.target === this.stageTarget || !event.target.closest?.("a, button, input, textarea, select, summary")
  }

  press(event) {
    if (event?.button > 0) return
    event?.preventDefault()
    if (event?.pointerId !== undefined) this.stageTarget.setPointerCapture?.(event.pointerId)
    this.holding = true

    switch (this.state) {
      case "idle":
      case "done":
        return this.charge()
      case "waiting":
        return this.idle("You pulled the line in too early. Nothing on the hook.")
      case "nibbling":
        return this.hook()
    }
  }

  release() {
    this.holding = false
    if (this.state === "charging") this.cast()
  }

  idle(message = "Hold to charge, let go to cast.") {
    this.stop()
    this.state = "idle"
    this.line = null
    this.placeMarker(...REST)
    this.say(message)
    this.powerTarget.hidden = true
    this.alertTarget.hidden = true
    this.reelTarget.hidden = true
    this.bobberTarget.toggleAttribute("hidden", true)
    this.lineTarget.setAttribute("d", "")
    this.resultTarget.hidden = true
  }

  // Power runs 0 → 1 → 0 at 1/1000 a millisecond while the button is held.
  charge() {
    this.stop()
    this.state = "charging"
    this.resultTarget.hidden = true
    this.bobberTarget.toggleAttribute("hidden", true)
    this.lineTarget.setAttribute("d", "")
    this.powerTarget.hidden = false
    this.say("Let go to cast.")
    const started = performance.now()
    const step = (now) => {
      if (this.state !== "charging") return
      const phase = ((now - started) / 1000) % 2
      this.power = phase < 1 ? phase : 2 - phase
      this.powerFillTarget.style.transform = `scaleY(${this.power})`
      this.frame = requestAnimationFrame(step)
    }
    this.frame = requestAnimationFrame(step)
  }

  // The bobber flies max(2, power × 4) tiles from the rod tip, as a level 0 cast does.
  cast() {
    this.stop()
    this.state = "casting"
    this.powerTarget.hidden = true
    this.say("Casting…")
    this.audio()

    const reach = Math.max(2, this.power * 4) * TILE
    const target = [ROD_TIP[0] + CAST_DIRECTION[0] * reach, ROD_TIP[1] + CAST_DIRECTION[1] * reach]
    this.bobberTarget.toggleAttribute("hidden", false)
    this.bobberTarget.classList.remove("is-bobbing", "is-nibbling")

    const request = this.post(this.castUrlValue, { power: this.power })
    const started = performance.now()
    const flight = 450
    const step = (now) => {
      if (this.state !== "casting") return
      const t = Math.min(1, (now - started) / flight)
      const x = ROD_TIP[0] + (target[0] - ROD_TIP[0]) * t
      const y = ROD_TIP[1] + (target[1] - ROD_TIP[1]) * t - Math.sin(t * Math.PI) * 40
      this.placeBobber(x, y)
      if (t < 1) this.frame = requestAnimationFrame(step)
      else this.wait(request)
    }
    this.frame = requestAnimationFrame(step)
  }

  async wait(request) {
    this.state = "waiting"
    this.bobberTarget.classList.add("is-bobbing")
    this.say("Waiting for a bite…")
    const line = await request
    if (this.state !== "waiting") return
    if (!line) return this.idle("The line snagged. Try again.")
    this.line = line
    this.timer = setTimeout(() => this.nibble(), line.bite_ms)
  }

  nibble() {
    this.state = "nibbling"
    this.alertTarget.hidden = false
    this.bobberTarget.classList.add("is-nibbling")
    this.say("Something bit! Click now!")
    this.chime([988, 1319], 0.09)
    this.timer = setTimeout(() => this.idle("It got away before you hooked it."), NIBBLE_MS)
  }

  hook() {
    this.stop()
    this.alertTarget.hidden = true
    this.state = "hooking"
    this.say("Hooked!")
    this.bobberTarget.classList.remove("is-bobbing", "is-nibbling")

    const [fromX, fromY] = this.bobberAt
    const started = performance.now()
    const step = (now) => {
      if (this.state !== "hooking") return
      const t = Math.min(1, (now - started) / 300)
      this.placeBobber(fromX + (ROD_TIP[0] - fromX) * t, fromY + (ROD_TIP[1] - fromY) * t - Math.sin(t * Math.PI) * 24)
      if (t < 1) this.frame = requestAnimationFrame(step)
      else this.reelIn()
    }
    this.frame = requestAnimationFrame(step)
  }

  reelIn() {
    this.state = "reeling"
    this.bobberTarget.toggleAttribute("hidden", true)
    this.lineTarget.setAttribute("d", "")
    this.say("Reel it in!")
    this.reelTarget.hidden = false
    this.perfectTarget.hidden = true
    this.reelTarget.style.setProperty("--fish-color", this.line.color)

    const { difficulty, motion } = this.line
    this.game = {
      difficulty, motion: MOTIONS[motion] ?? 0,
      barPos: TRACK - BAR_HEIGHT, barSpeed: 0,
      fishPos: 508, fishSpeed: 0, fishTarget: (100 - difficulty) / 100 * FISH_ROOM, fishAcceleration: 0,
      floaterSinker: 0, progress: 0.3, perfect: true, inBar: false,
      scale: 0, fading: "in", shrinks: 0, sizeTimer: SIZE_MS, reelRotation: 0, shake: 0, ending: null
    }
    this.run()
  }

  run() {
    let last = performance.now()
    let carry = 0
    const step = (now) => {
      if (this.state !== "reeling") return
      carry += Math.min(now - last, 250)
      last = now
      while (carry >= TICK && this.state === "reeling") {
        carry -= TICK
        this.tick()
      }
      if (this.state === "reeling") {
        this.render(now)
        this.frame = requestAnimationFrame(step)
      }
    }
    this.render(last)
    this.frame = requestAnimationFrame(step)
  }

  // The minigame pops in, plays, shakes on the result for half a second, then shrinks away.
  tick() {
    const g = this.game
    if (g.fading === "in") {
      g.scale = Math.min(1, g.scale + 0.05)
      if (g.scale === 1) g.fading = null
      return
    }
    if (g.ending) {
      if (g.shake > 0) {
        g.shake -= TICK
        return
      }
      g.scale = Math.max(0, g.scale - 0.05)
      if (g.scale === 0) g.ending === "caught" ? this.caught() : this.escape()
      return
    }
    this.play()
  }

  play() {
    const g = this.game
    const d = g.difficulty

    if (Math.random() < d * (g.motion === 2 ? 20 : 1) / 4000 && (g.motion !== 2 || g.fishTarget === -1)) {
      const below = FISH_ROOM - g.fishPos
      const above = g.fishPos
      const percent = Math.min(99, d + between(10, 45)) / 100
      g.fishTarget = g.fishPos + between(Math.floor(Math.min(-above, below)), Math.floor(below)) * percent
    }
    if (g.motion === 4) g.floaterSinker = Math.max(g.floaterSinker - 0.01, -1.5)
    if (g.motion === 3) g.floaterSinker = Math.min(g.floaterSinker + 0.01, 1.5)

    if (Math.abs(g.fishPos - g.fishTarget) > 3 && g.fishTarget !== -1) {
      g.fishAcceleration = (g.fishTarget - g.fishPos) / (between(10, 30) + (100 - Math.min(100, d)))
      g.fishSpeed += (g.fishAcceleration - g.fishSpeed) / 5
    } else if (g.motion !== 2 && Math.random() < d / 2000) {
      g.fishTarget = g.fishPos + (Math.random() < 0.5 ? between(-100, -51) : between(50, 101))
    } else {
      g.fishTarget = -1
    }
    if (g.motion === 1 && Math.random() < d / 1000) {
      g.fishTarget = g.fishPos + (Math.random() < 0.5 ? between(-100 - d * 2, -51) : between(50, 101 + d * 2))
    }
    g.fishTarget = Math.max(-1, Math.min(g.fishTarget, FISH_ROOM))
    g.fishPos = Math.min(FISH_MAX, Math.max(0, g.fishPos + g.fishSpeed + g.floaterSinker))

    let inBar = g.fishPos + 12 <= g.barPos - 32 + BAR_HEIGHT && g.fishPos - 16 >= g.barPos - 32
    if (g.fishPos >= FISH_ROOM - BAR_HEIGHT && g.barPos >= TRACK - BAR_HEIGHT - 4) inBar = true

    let gravity = this.holding ? -0.25 : 0.25
    if (this.holding && gravity < 0 && (g.barPos === 0 || g.barPos === TRACK - BAR_HEIGHT)) g.barSpeed = 0
    if (inBar) gravity *= 0.6
    g.barSpeed += gravity
    g.barPos += g.barSpeed
    if (g.barPos + BAR_HEIGHT > TRACK) {
      g.barPos = TRACK - BAR_HEIGHT
      g.barSpeed = -g.barSpeed * 2 / 3
    } else if (g.barPos < 0) {
      g.barPos = 0
      g.barSpeed = -g.barSpeed * 2 / 3
    }

    if (inBar) {
      g.progress += 0.002
      g.reelRotation += Math.PI / 8
    } else {
      g.perfect = false
      g.progress -= 0.003
      g.reelRotation -= Math.PI / Math.max(10, 200 - Math.abs(g.fishPos - (g.barPos + BAR_HEIGHT / 2)))
      g.sizeTimer -= TICK
      if (g.sizeTimer <= 0) {
        g.shrinks += 1
        g.sizeTimer = SIZE_MS
      }
    }
    g.progress = Math.min(1, Math.max(0, g.progress))
    g.inBar = inBar

    if (g.progress >= 1) this.end("caught")
    else if (g.progress <= 0) this.end("escaped")
  }

  end(result) {
    const g = this.game
    g.ending = result
    g.shake = SHAKE_MS
    if (result === "caught") {
      this.chime([784, 988, 1175, 1568], 0.08)
      if (g.perfect) this.showPerfect()
    } else {
      this.chime([392, 294], 0.14)
    }
  }

  showPerfect() {
    this.perfectTarget.hidden = false
    setTimeout(() => { this.perfectTarget.hidden = true }, PERFECT_MS)
  }

  render(now) {
    const g = this.game
    const scale = this.trackTarget.clientHeight / TRACK
    const shake = g.shake > 0 ? () => (Math.random() * 2 - 1) * 3 : () => 0
    this.reelBodyTarget.style.transform = `translate(${shake()}px, ${shake()}px) scale(${g.scale})`
    this.barTarget.style.height = `${BAR_HEIGHT * scale}px`
    this.barTarget.style.transform = `translateY(${g.barPos * scale}px)`
    this.barTarget.style.opacity = g.inBar ? 1 : 0.25 + (Math.sin(now / 100) + 1) / 2 * 0.5
    this.fishTarget.style.transform = `translateY(${g.fishPos * scale}px)`
    this.progressTarget.style.transform = `scaleY(${g.progress})`
    this.progressTarget.style.setProperty("--progress-hue", `${Math.round(g.progress * 120)}deg`)
    this.handleTarget.style.transform = `rotate(${g.reelRotation}rad)`
  }

  escape() {
    this.stop()
    this.state = "done"
    this.reelTarget.hidden = true
    this.placeMarker(...REST)
    this.say("The fish escaped. Hold to cast again.")
  }

  async caught() {
    this.stop()
    this.state = "sending"
    this.reelTarget.hidden = true
    const { perfect, shrinks } = this.game
    const catchData = await this.post(this.reelUrlValue, { token: this.line.token, perfect, shrinks })
    if (this.state !== "sending") {
      if (catchData?.record) this.remember(catchData.key, catchData.species, catchData.grams, catchData.color)
      return
    }
    this.state = "done"
    this.placeMarker(...REST)
    if (!catchData) return this.say("The line tangled on the way in. Hold to cast again.")

    this.show(catchData)
    this.say(`You caught ${/^[aeiou]/i.test(catchData.species) ? "an" : "a"} ${catchData.species}! Hold to cast again.`)
  }

  show({ species, key, grams, color, perfect, record }) {
    this.resultTarget.style.setProperty("--fish-color", color)
    this.resultNameTarget.textContent = species
    this.resultWeightTarget.textContent = this.weight(grams)
    this.resultTagsTarget.textContent = [perfect && "Perfect", record && "New record"].filter(Boolean).join(" · ")
    this.resultTarget.hidden = false
    if (record) this.remember(key, species, grams, color)
  }

  remember(key, species, grams, color) {
    const item = this.recordsTarget.querySelector(`[data-species="${key}"]`)
    if (!item) return

    item.classList.add("is-caught")
    item.style.setProperty("--fish-color", color)
    item.querySelector(".fishing__record-name").textContent = species
    item.querySelector(".fishing__record-weight").textContent = this.weight(grams)
    if (this.hasCaughtTarget) this.caughtTarget.textContent = this.recordsTarget.querySelectorAll(".is-caught").length
  }

  placeBobber(x, y) {
    this.bobberAt = [x, y]
    this.placeMarker(x, y)
    this.bobberTarget.setAttribute("transform", `translate(${x.toFixed(1)} ${y.toFixed(1)})`)
    const sag = [(ROD_TIP[0] + x) / 2 - 8, Math.max(ROD_TIP[1], y) + 6]
    this.lineTarget.setAttribute("d", `M${ROD_TIP.join(",")}Q${sag.map((n) => n.toFixed(1)).join(",")} ${x.toFixed(1)},${y.toFixed(1)}`)
  }

  // The alert and status follow the bobber: map units become percentages of the water's viewBox.
  placeMarker(x, y) {
    const { x: left, y: top, width, height } = this.waterTarget.viewBox.baseVal
    this.markerTarget.style.left = `${((x - left) / width * 100).toFixed(2)}%`
    this.markerTarget.style.top = `${((y - top) / height * 100).toFixed(2)}%`
  }

  weight(grams) {
    return grams < 1000 ? `${grams} g` : `${(grams / 1000).toFixed(2)} kg`
  }

  say(message) {
    this.statusTarget.textContent = message
  }

  stop() {
    cancelAnimationFrame(this.frame)
    clearTimeout(this.timer)
  }

  // Stardew signals a bite with a chime; the audio context can only start inside a press.
  audio() {
    try {
      this.sound ||= new AudioContext()
      if (this.sound.state === "suspended") this.sound.resume()
    } catch {
      this.sound = null
    }
  }

  chime(notes, length) {
    const context = this.sound
    if (!context) return
    notes.forEach((frequency, i) => {
      const start = context.currentTime + i * length
      const tone = context.createOscillator()
      const gain = context.createGain()
      tone.type = "triangle"
      tone.frequency.value = frequency
      gain.gain.setValueAtTime(0.0001, start)
      gain.gain.exponentialRampToValueAtTime(0.18, start + 0.01)
      gain.gain.exponentialRampToValueAtTime(0.0001, start + length * 1.6)
      tone.connect(gain).connect(context.destination)
      tone.start(start)
      tone.stop(start + length * 1.7)
    })
  }

  async post(url, body) {
    try {
      const response = await fetch(url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content
        },
        body: JSON.stringify(body)
      })
      return response.ok ? await response.json() : null
    } catch {
      return null
    }
  }
}
