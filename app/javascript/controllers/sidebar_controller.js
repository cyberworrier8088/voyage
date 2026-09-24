import { Controller } from "@hotwired/stimulus"
import { SETTINGS, chosen, choose } from "settings"

// Turbo swaps the page under a still pointer, so :hover is lost until the next move.
let open = false

export default class extends Controller {
  static targets = ["pin"]
  static OPEN = "is-open"
  static PINNED = "is-pinned"
  static GRACE = 300

  connect() {
    this.element.addEventListener("pointerenter", this.enter)
    this.element.addEventListener("pointerleave", this.leave)
    this.sync()

    if (open && !this.pinned) {
      this.element.classList.add(this.constructor.OPEN)
      document.addEventListener("pointermove", this.settle, { once: true })
    }
  }

  disconnect() {
    this.element.removeEventListener("pointerenter", this.enter)
    this.element.removeEventListener("pointerleave", this.leave)
    document.removeEventListener("pointermove", this.settle)
    clearTimeout(this.closing)
  }

  get pinned() {
    return chosen(SETTINGS.sidebar)
  }

  pin() {
    choose(SETTINGS.sidebar, !this.pinned)
    this.sync()
  }

  sync() {
    const pinned = this.pinned
    this.element.classList.toggle(this.constructor.PINNED, pinned)
    if (pinned) this.element.classList.add(this.constructor.OPEN)
    if (this.hasPinTarget) this.pinTarget.setAttribute("aria-pressed", String(pinned))
  }

  enter = (event) => {
    if (event.pointerType !== "mouse") return

    clearTimeout(this.closing)
    open = true
    this.element.classList.add(this.constructor.OPEN)
  }

  // The pin sits a little apart from the links, so a brief gap between children must not close it.
  leave = () => {
    clearTimeout(this.closing)
    this.closing = setTimeout(this.close, this.constructor.GRACE)
  }

  close = () => {
    open = false
    if (!this.pinned) this.element.classList.remove(this.constructor.OPEN)
  }

  settle = (event) => {
    if (!this.element.contains(event.target)) this.close()
  }
}
