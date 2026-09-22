import { Controller } from "@hotwired/stimulus"
import { burst } from "sparks"
import { reducedMotion } from "settings"
import { preload, press } from "sound"

export default class extends Controller {
  static values = {
    burst: { type: Number, default: 0 },
    tone: { type: String, default: "gold" }
  }

  static PRESSED = "is-pressed"
  static SPRUNG = "is-sprung"

  connect() {
    preload("press")
    this.element.addEventListener("pointerdown", this.down)
    this.element.addEventListener("pointerup", this.release)
    this.element.addEventListener("pointercancel", this.up)
    this.element.addEventListener("pointerleave", this.up)
    this.element.addEventListener("keydown", this.keydown)
    this.element.addEventListener("keyup", this.keyup)
    this.element.addEventListener("animationend", this.settle)
  }

  disconnect() {
    this.element.removeEventListener("pointerdown", this.down)
    this.element.removeEventListener("pointerup", this.release)
    this.element.removeEventListener("pointercancel", this.up)
    this.element.removeEventListener("pointerleave", this.up)
    this.element.removeEventListener("keydown", this.keydown)
    this.element.removeEventListener("keyup", this.keyup)
    this.element.removeEventListener("animationend", this.settle)
    this.element.classList.remove(this.constructor.PRESSED, this.constructor.SPRUNG)
  }

  down = (event) => {
    if (event.button !== undefined && event.button !== 0) return
    if (this.disabled) return

    this.element.classList.add(this.constructor.PRESSED)
    press()
  }

  up = () => {
    this.element.classList.remove(this.constructor.PRESSED)
  }

  release = () => {
    if (!this.element.classList.contains(this.constructor.PRESSED)) return

    this.up()
    this.spring()
  }

  keydown = (event) => {
    if (event.repeat || !this.pressKey(event)) return

    this.element.classList.add(this.constructor.PRESSED)
    press()
  }

  keyup = (event) => {
    if (!this.pressKey(event)) return

    this.release()
  }

  spring() {
    if (reducedMotion()) return

    this.element.classList.remove(this.constructor.SPRUNG)
    void this.element.offsetWidth
    this.element.classList.add(this.constructor.SPRUNG)

    if (this.burstValue > 0) burst(this.element, { tier: this.burstValue, tone: this.toneValue })
  }

  settle = (event) => {
    if (event.animationName === "key-spring") this.element.classList.remove(this.constructor.SPRUNG)
  }

  pressKey(event) {
    if (event.target !== this.element) return false
    if (event.key === " ") return true

    return event.key === "Enter" && this.element.tagName !== "A"
  }

  get disabled() {
    return this.element.disabled || this.element.getAttribute("aria-disabled") === "true"
  }
}
