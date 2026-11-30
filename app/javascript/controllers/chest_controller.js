import { Controller } from "@hotwired/stimulus"
import { burst } from "sparks"
import { chime } from "sound"
import { SETTINGS, enabled, choose, reducedMotion } from "settings"

export default class extends Controller {
  static targets = ["root", "kicker", "title", "chest", "rewards", "coins", "coinsNumber", "hours",
                    "hoursNumber", "gem", "note", "after", "skipBox", "link"]
  static BEAT = 260

  disconnect() {
    this.clear()
  }

  // Cecil's bubble is outside this controller, so it sends the same fields as a window event.
  open(event) {
    const d = event.detail?.opener ? event.detail : event.currentTarget.dataset
    const p = { title: d.title, verdict: d.verdict, coins: Number(d.coins), paid: d.paid === "1",
                hours: Number(d.hours), gem: d.gem === "1", note: d.note, href: d.href }
    this.opener = event.detail?.opener || event.currentTarget
    this.clear()
    this.approved = p.verdict === "approved"
    this.kickerTarget.textContent = this.approved ? "Approved" : "Rejected"
    this.titleTarget.textContent = p.title
    this.coinsTarget.hidden = !this.approved || !p.coins
    this.coinsNumberTarget.textContent = "0"
    this.hoursTarget.hidden = !this.approved || !p.hours
    this.hoursNumberTarget.textContent = "0"
    this.gemTarget.hidden = !this.approved || !p.gem
    this.linkTarget.href = p.href
    this.noteTarget.textContent = this.approved && !p.paid && !p.coins
      ? "You'll get the payout once the integrity check on your hours passes."
      : p.note || ""
    this.rootTarget.classList.toggle("is-plain", !this.approved)
    this.chestTarget.classList.remove("is-rattling", "is-open")
    this.rewardsTarget.querySelectorAll(".chest__reward").forEach(r => r.classList.remove("is-out"))
    this.afterTarget.hidden = true
    this.skipBoxTarget.checked = !enabled(SETTINGS.chest)
    this.rootTarget.hidden = false
    this.rootTarget.setAttribute("role", "dialog")
    this.rootTarget.setAttribute("aria-modal", "true")
    this.rootTarget.setAttribute("data-controller", "modal")
    this.target = { coins: Number(p.coins) || 0, hours: Number(p.hours) || 0 }
    if (!this.approved || !enabled(SETTINGS.chest) || reducedMotion()) return this.finish()
    this.play()
  }

  play() {
    this.playing = true
    this.chestTarget.classList.add("is-rattling")
    this.timers = [
      setTimeout(() => {
        this.chestTarget.classList.remove("is-rattling")
        this.chestTarget.classList.add("is-open")
        burst(this.chestTarget, { tier: 2, tone: "gold" })
        chime(2)
      }, 900),
      setTimeout(() => this.reveal(this.coinsTarget, () => this.countUp(this.coinsNumberTarget, this.target.coins)), 1300),
      setTimeout(() => this.reveal(this.hoursTarget, () => this.countUp(this.hoursNumberTarget, this.target.hours, 1)), 1300 + this.constructor.BEAT * 2),
      setTimeout(() => this.reveal(this.gemTarget), 1300 + this.constructor.BEAT * 4),
      setTimeout(() => this.finish(), 1300 + this.constructor.BEAT * 6)
    ]
  }

  reveal(element, then) {
    if (element.hidden) return
    element.classList.add("is-out")
    if (then) then()
  }

  countUp(element, to, decimals = 0) {
    const start = performance.now()
    const tick = (now) => {
      const share = Math.min(1, (now - start) / 600)
      element.textContent = (to * (1 - Math.pow(1 - share, 3))).toFixed(decimals)
      if (share < 1) this.frame = requestAnimationFrame(tick)
    }
    this.frame = requestAnimationFrame(tick)
  }

  skip() {
    if (this.playing) this.finish()
  }

  finish() {
    this.clear()
    this.playing = false
    this.chestTarget.classList.remove("is-rattling")
    this.chestTarget.classList.add("is-open")
    this.coinsNumberTarget.textContent = String(this.target.coins)
    this.hoursNumberTarget.textContent = this.target.hours.toFixed(1)
    this.rewardsTarget.querySelectorAll(".chest__reward").forEach(r => { if (!r.hidden) r.classList.add("is-out") })
    this.afterTarget.hidden = false
  }

  toggleSkip(event) {
    choose(SETTINGS.chest, !event.currentTarget.checked)
  }

  close() {
    this.clear()
    this.playing = false
    this.rootTarget.removeAttribute("data-controller")
    this.rootTarget.hidden = true
    this.opener?.focus?.()
  }

  clear() {
    (this.timers || []).forEach(clearTimeout)
    this.timers = []
    if (this.frame) cancelAnimationFrame(this.frame)
  }
}
