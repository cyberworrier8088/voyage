import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, THEME_CHANGED, chosen, darkTheme, enabled, sampleFrame } from "settings"
import { weather, thunder } from "sound"
import { consumer } from "cable"

// The canvas is drawn at a fraction of the stage size and scaled up pixelated, to match the map art.
const SCALE = 0.5
const LOW_SCALE = 0.25

// stars, moon and shootingStars are drawn only in the dark theme.
const KINDS = {
  clear: { drops: 0, clouds: 2, cloudAlpha: 0.06, stars: true, moon: true },
  rainbow: { drops: 0, clouds: 2, cloudAlpha: 0.06, stars: true, shootingStars: true },
  cloudy: { drops: 0, clouds: 7, cloudAlpha: 0.14 },
  rain: { drops: 1.6, speed: 520, slant: 0.22, length: 9, clouds: 5, cloudAlpha: 0.06 },
  storm: { drops: 2.6, speed: 760, slant: 0.42, length: 13, clouds: 6, cloudAlpha: 0.08, lightning: true },
  snow: { flakes: 1.4, clouds: 3, cloudAlpha: 0.08 }
}

// Particles per 10,000 canvas pixels at density 1.
const DENSITY = 0.9

export default class extends Controller {
  static targets = ["canvas", "flash"]
  static values = { kind: String }

  connect() {
    this.kind = KINDS[this.kindValue] ? this.kindValue : "clear"
    this.recipe = KINDS[this.kind]
    this.canvasContext = this.canvasTarget.getContext("2d")
    this.splashes = []
    this.night = darkTheme()
    this.sampleFrames = !this.element.querySelector(":scope > .map-water")

    this.resize = new ResizeObserver(() => this.#fit())
    this.resize.observe(this.element)
    this.visible = true
    this.intersection = new IntersectionObserver(([entry]) => {
      this.visible = entry.isIntersecting
      this.#schedule()
    })
    this.intersection.observe(this.element)
    this.onChange = () => this.#settingsChanged()
    window.addEventListener(SETTINGS_CHANGED, this.onChange)
    document.addEventListener("visibilitychange", this.onChange)
    this.onTheme = () => this.#themeChanged()
    window.addEventListener(THEME_CHANGED, this.onTheme)

    this.#fit()
    weather(this.kind)
    this.#scheduleLightning()
    this.subscription = consumer().subscriptions.create("MapWeatherChannel", {
      received: (message) => this.#change(message)
    })
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    clearTimeout(this.lightning)
    clearTimeout(this.rumble)
    this.resize.disconnect()
    this.intersection.disconnect()
    window.removeEventListener(SETTINGS_CHANGED, this.onChange)
    window.removeEventListener(THEME_CHANGED, this.onTheme)
    document.removeEventListener("visibilitychange", this.onChange)
    this.subscription?.unsubscribe()
    this.subscription = null
    weather(null)
  }

  #change({ key, label, emoji, night_label: nightLabel, night_emoji: nightEmoji }) {
    if (!KINDS[key] || key === this.kind) return

    this.element.classList.replace(`map-weather--${this.kind}`, `map-weather--${key}`)
    this.kind = key
    this.kindValue = key
    this.recipe = KINDS[key]
    this.splashes = []
    this.#populate(this.canvasTarget.width, this.canvasTarget.height)
    this.#draw(0)
    this.#schedule()
    weather(key)
    clearTimeout(this.lightning)
    clearTimeout(this.rumble)
    this.#scheduleLightning()

    // An admin setting the rainbow starts a new one, so its pot is full again.
    const pot = this.element.querySelector("[data-rainbow-pot]")
    if (pot && key === "rainbow") pot.disabled = false

    const chip = document.querySelector("[data-weather-chip]")
    if (!chip) return
    chip.querySelector("[data-weather-emoji]").textContent = emoji
    chip.querySelector("[data-weather-label]").textContent = label
    chip.querySelector("[data-weather-night-emoji]").textContent = nightEmoji
    chip.querySelector("[data-weather-night-label]").textContent = nightLabel
  }

  #settingsChanged() {
    weather(this.kind)
    this.#fit()
    this.#schedule()
  }

  #themeChanged() {
    this.night = darkTheme()
    this.#populate(this.canvasTarget.width, this.canvasTarget.height)
    this.#draw(0)
    this.#schedule()
  }

  #animating() {
    return this.visible && !document.hidden && enabled(SETTINGS.transitions) && !chosen(SETTINGS.reduced)
  }

  #fit() {
    this.low = chosen(SETTINGS.lowWater)
    const scale = this.low ? LOW_SCALE : SCALE
    const width = Math.max(1, Math.round(this.element.clientWidth * scale))
    const height = Math.max(1, Math.round(this.element.clientHeight * scale))
    if (width === this.canvasTarget.width && height === this.canvasTarget.height && this.particles) return

    this.canvasTarget.width = width
    this.canvasTarget.height = height
    this.#populate(width, height)
    this.last = performance.now()
    this.#draw(0)
    this.#schedule()
  }

  #populate(width, height) {
    const { drops = 0, flakes = 0, clouds = 0 } = this.recipe
    const count = (density) => Math.round((width * height / 10000) * DENSITY * density)

    this.particles = [
      ...Array.from({ length: count(drops) }, () => this.#drop(width, height, true)),
      ...Array.from({ length: count(flakes) }, () => this.#flake(width, height, true))
    ]
    this.clouds = Array.from({ length: clouds }, () => this.#cloud(width, height))
    this.stars = this.night && this.recipe.stars ? Array.from({ length: count(2) }, () => this.#star(width, height)) : []
    this.shootingStar = null
    this.nextShootingStar = 1 + Math.random() * 2
  }

  #star(width, height) {
    return {
      x: Math.round(Math.random() * width),
      y: Math.round(Math.random() * height),
      size: Math.random() < 0.25 ? 2 : 1,
      phase: Math.random() * Math.PI * 2,
      rate: 1 + Math.random() * 2
    }
  }

  #drop(width, height, anywhere) {
    const { speed, slant } = this.recipe
    return {
      type: "drop",
      x: Math.random() * (width + height * slant) - height * slant,
      y: anywhere ? Math.random() * height : -20,
      v: speed * SCALE * (0.8 + Math.random() * 0.4),
      // Each drop hits the ground somewhere on the map, not at the bottom edge of the screen.
      ground: height * (0.15 + Math.random() * 0.85)
    }
  }

  #flake(width, height, anywhere) {
    return {
      type: "flake",
      x: Math.random() * width,
      y: anywhere ? Math.random() * height : -4,
      v: (14 + Math.random() * 22),
      r: Math.random() < 0.4 ? 3 : 2,
      phase: Math.random() * Math.PI * 2
    }
  }

  #cloud(width, height) {
    return {
      x: Math.random() * width,
      y: Math.random() * height,
      r: Math.max(width, height) * (0.25 + Math.random() * 0.25),
      v: 6 + Math.random() * 5
    }
  }

  #schedule() {
    cancelAnimationFrame(this.frame)
    if (!this.#animating()) return

    this.frame = requestAnimationFrame((now) => {
      if (this.sampleFrames) sampleFrame(now)
      if (now - this.last >= this.#frameInterval()) {
        const dt = Math.min(0.1, (now - this.last) / 1000)
        this.last = now
        this.#draw(dt)
      }
      this.#schedule()
    })
  }

  // Rain and snow use 30fps, or 15fps in low map quality. Still skies need 15fps.
  #frameInterval() {
    const moving = this.recipe.drops || this.recipe.flakes || this.shootingStar
    return (moving && !this.low ? 1000 / 30 : 1000 / 15) - 1
  }

  #draw(dt) {
    const ctx = this.canvasContext
    const { width, height } = this.canvasTarget
    ctx.clearRect(0, 0, width, height)

    if (this.stars.length) this.#drawStars(ctx, dt)
    if (this.night && this.recipe.moon) this.#drawMoon(ctx, width, height)
    if (this.night && this.recipe.shootingStars) this.#drawShootingStar(ctx, width, height, dt)
    this.#drawClouds(ctx, width, height, dt)
    if (this.recipe.drops) this.#drawRain(ctx, width, height, dt)
    if (this.recipe.flakes) this.#drawSnow(ctx, width, height, dt)
  }

  #drawStars(ctx, dt) {
    for (const star of this.stars) {
      star.phase += star.rate * dt
      ctx.fillStyle = `rgb(253 250 241 / ${0.35 + 0.65 * (0.5 + 0.5 * Math.sin(star.phase))})`
      ctx.fillRect(star.x, star.y, star.size, star.size)
    }
  }

  #drawMoon(ctx, width, height) {
    const r = Math.max(5, Math.round(Math.min(width, height) * 0.028))
    const x = Math.round(width * 0.9)
    const y = Math.round(height * 0.15)
    ctx.fillStyle = "#f3eedb"
    ctx.beginPath()
    ctx.arc(x, y, r, 0, Math.PI * 2)
    ctx.fill()
    ctx.fillStyle = "#e7d9c1"
    ctx.beginPath()
    ctx.arc(x - r * 0.35, y - r * 0.2, r * 0.22, 0, Math.PI * 2)
    ctx.arc(x + r * 0.3, y + r * 0.35, r * 0.15, 0, Math.PI * 2)
    ctx.fill()
  }

  // One streak at a time, crossing the upper half of the map from right to left.
  #drawShootingStar(ctx, width, height, dt) {
    if (!this.shootingStar) {
      this.nextShootingStar -= dt
      if (this.nextShootingStar > 0 || dt === 0) return

      this.shootingStar = { x: width * (0.5 + Math.random() * 0.5), y: height * Math.random() * 0.3, age: 0 }
      this.nextShootingStar = 3 + Math.random() * 5
    }

    const star = this.shootingStar
    star.age += dt
    const life = 0.9
    if (star.age > life) {
      this.shootingStar = null
      return
    }

    const travel = width * 0.35 * (star.age / life)
    const headX = star.x - travel
    const headY = star.y + travel * 0.45
    const fade = 1 - star.age / life
    for (let i = 0; i < 8; i++) {
      ctx.fillStyle = `rgb(253 250 241 / ${fade * (1 - i / 8)})`
      ctx.fillRect(Math.round(headX + i * 4), Math.round(headY - i * 1.8), i === 0 ? 3 : 2, i === 0 ? 3 : 2)
    }
  }

  #drawClouds(ctx, width, height, dt) {
    const alpha = this.recipe.cloudAlpha ?? 0
    // Dark clouds vanish against the night map, so they turn pale.
    const tone = this.night ? "190 196 225" : "20 30 45"
    for (const cloud of this.clouds) {
      cloud.x += cloud.v * SCALE * dt
      if (cloud.x - cloud.r > width) cloud.x = -cloud.r

      const gradient = ctx.createRadialGradient(cloud.x, cloud.y, 0, cloud.x, cloud.y, cloud.r)
      gradient.addColorStop(0, `rgb(${tone} / ${alpha})`)
      gradient.addColorStop(1, `rgb(${tone} / 0)`)
      ctx.fillStyle = gradient
      ctx.fillRect(cloud.x - cloud.r, cloud.y - cloud.r, cloud.r * 2, cloud.r * 2)
    }
  }

  #drawRain(ctx, width, height, dt) {
    const { slant, length } = this.recipe
    ctx.strokeStyle = this.night ? "rgb(170 195 235 / 0.5)" : "rgb(210 230 255 / 0.55)"
    ctx.lineWidth = 1
    ctx.beginPath()
    for (const [i, drop] of this.particles.entries()) {
      drop.y += drop.v * dt
      drop.x += drop.v * slant * dt
      if (drop.y >= drop.ground) {
        if (this.splashes.length < 200) this.splashes.push({ x: drop.x, y: drop.ground, age: 0 })
        this.particles[i] = this.#drop(width, height, false)
        continue
      }
      ctx.moveTo(Math.round(drop.x), Math.round(drop.y))
      ctx.lineTo(Math.round(drop.x - length * slant), Math.round(drop.y - length))
    }
    ctx.stroke()

    ctx.lineWidth = 1
    this.splashes = this.splashes.filter((splash) => {
      splash.age += dt
      if (splash.age > 0.3) return false

      const t = splash.age / 0.3
      ctx.strokeStyle = this.night ? `rgb(180 205 240 / ${0.5 * (1 - t)})` : `rgb(220 238 255 / ${0.6 * (1 - t)})`
      ctx.beginPath()
      ctx.ellipse(splash.x, splash.y, 1 + t * 4, 0.5 + t * 2, 0, 0, Math.PI * 2)
      ctx.stroke()
      return true
    })
  }

  #drawSnow(ctx, width, height, dt) {
    ctx.fillStyle = this.night ? "rgb(255 255 255 / 0.95)" : "rgb(255 255 255 / 0.85)"
    for (const [i, flake] of this.particles.entries()) {
      flake.phase += dt
      flake.y += flake.v * dt
      flake.x += Math.sin(flake.phase) * 8 * dt
      if (flake.y > height + 4) {
        this.particles[i] = this.#flake(width, height, false)
        continue
      }
      ctx.fillRect(Math.round(flake.x), Math.round(flake.y), flake.r, flake.r)
    }
  }

  // Flashes are skipped when motion is off; the thunder still rolls if sound is on.
  #scheduleLightning() {
    if (!this.recipe.lightning) return

    this.lightning = setTimeout(() => {
      if (document.hidden) return this.#scheduleLightning()

      const distance = Math.random()
      if (this.#animating() && this.hasFlashTarget) {
        this.flashTarget.classList.remove("is-striking")
        void this.flashTarget.offsetWidth
        this.flashTarget.style.setProperty("--strike", (0.5 - distance * 0.3) * (this.night ? 1.4 : 1))
        this.flashTarget.classList.add("is-striking")
      }
      this.rumble = setTimeout(() => thunder(distance), 200 + distance * 1800)
      this.#scheduleLightning()
    }, 7000 + Math.random() * 11000)
  }
}
