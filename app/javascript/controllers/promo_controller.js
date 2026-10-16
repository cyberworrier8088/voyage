import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

const KEY = "keep:promo-dismissed"

export default class extends Controller {
  static SHOWN = "is-shown"

  connect() {
    if (this.dismissed()) return this.element.remove()

    this.element.hidden = false
    this.frame = requestAnimationFrame(() => {
      this.frame = requestAnimationFrame(() => this.element.classList.add(this.constructor.SHOWN))
    })
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
  }

  dismiss() {
    this.remember()
    if (reducedMotion()) return this.element.remove()

    this.element.classList.remove(this.constructor.SHOWN)
    const leaving = this.element.getAnimations().find((a) => a instanceof CSSTransition)
    if (!leaving) return this.element.remove()

    leaving.finished.then(() => this.element.remove(), () => this.element.remove())
  }

  dismissed() {
    try {
      return window.sessionStorage.getItem(KEY) !== null
    } catch {
      return false
    }
  }

  remember() {
    try {
      window.sessionStorage.setItem(KEY, "1")
    } catch {
    }
  }
}
