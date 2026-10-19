import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

// Removed at once under reduced motion, or if the animation never fires, so dismiss can't silently do nothing.
export default class extends Controller {
  static LEAVING = "is-leaving"
  static values = { delay: { type: Number, default: 3000 } }

  connect() {
    this.start()
  }

  disconnect() {
    this.stop()
  }

  start() {
    this.stop()
    if (this.delayValue <= 0) return
    this.timer = setTimeout(() => this.dismiss(), this.delayValue)
  }

  stop() {
    clearTimeout(this.timer)
    this.timer = null
  }

  dismiss() {
    this.stop()
    if (reducedMotion()) return this.element.remove()

    this.element.classList.add(this.constructor.LEAVING)
    const leaving = this.element.getAnimations().find((a) => a.animationName === "toast-out")
    if (!leaving) return this.element.remove()

    leaving.finished.then(() => this.element.remove(), () => this.element.remove())
  }
}
