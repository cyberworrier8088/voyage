import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"
import { blip, voice } from "sound"

const SEEN = "campaign-lines-seen"
const KEPT = 300

function seen() {
  try {
    return JSON.parse(localStorage.getItem(SEEN)) || []
  } catch {
    return []
  }
}

// Types a campaign dialogue line the first time this browser shows it; after that the line appears whole.
export default class extends Controller {
  static targets = ["text"]
  static values = { key: String, speaker: String }

  static SPEED = 62
  static BLIP_GAP = 55
  static BLIP_ON = /[\p{L}\p{N}]/u

  connect() {
    if (!this.hasTextTarget || seen().includes(this.keyValue) || !enabled(SETTINGS.typing)) return

    this.full = this.textTarget.textContent
    this.watcher = new IntersectionObserver((entries) => {
      const visible = entries.some((entry) => entry.isIntersecting)
      if (visible && !this.started) seen().includes(this.keyValue) ? this.settle() : this.start()
      if (!visible && this.started) this.settle()
    })
    this.watcher.observe(this.element)
  }

  disconnect() {
    this.settle()
  }

  start() {
    this.started = true
    this.remember()
    this.textTarget.style.minHeight = `${this.textTarget.offsetHeight}px`
    this.textTarget.textContent = ""
    this.element.dataset.typing = "true"
    this.element.closest("[aria-live]")?.setAttribute("aria-busy", "true")
    this.voice = voice(this.speakerValue)
    this.typedAt = null
    this.blippedAt = -Infinity
    this.frame = requestAnimationFrame(this.tick)
  }

  tick = (now) => {
    this.typedAt ??= now
    const count = Math.floor(((now - this.typedAt) / 1000) * this.constructor.SPEED)
    const fresh = this.full.slice(this.textTarget.textContent.length, count)
    this.textTarget.textContent = this.full.slice(0, count)

    if (now - this.blippedAt >= this.constructor.BLIP_GAP && this.constructor.BLIP_ON.test(fresh)) {
      blip(this.voice)
      this.blippedAt = now
    }
    if (count >= this.full.length) return this.settle()

    this.frame = requestAnimationFrame(this.tick)
  }

  skip() {
    if (this.element.dataset.typing) this.settle()
  }

  settle() {
    cancelAnimationFrame(this.frame)
    this.watcher?.disconnect()
    this.watcher = null
    if (this.full !== undefined) this.textTarget.textContent = this.full
    this.textTarget.style.minHeight = ""
    delete this.element.dataset.typing
    this.element.closest("[aria-live]")?.removeAttribute("aria-busy")
  }

  remember() {
    const keys = seen().filter((key) => key !== this.keyValue)
    keys.push(this.keyValue)
    try {
      localStorage.setItem(SEEN, JSON.stringify(keys.slice(-KEPT)))
    } catch {}
  }
}
