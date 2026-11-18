import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

const KEY = "keep:promo-dismissed"

export default class extends Controller {
  static LEAVING = "is-leaving"

  connect() {
    if (this.dismissed()) return this.element.remove()

    this.element.hidden = false
  }

  dismiss() {
    this.remember()
    if (reducedMotion()) return this.element.remove()

    this.element.classList.add(this.constructor.LEAVING)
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
