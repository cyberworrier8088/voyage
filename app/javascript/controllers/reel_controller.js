import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

// The track holds every card twice, so scrolling past the first copy wraps back by half.
export default class extends Controller {
  static values = {
    speed: { type: Number, default: 40 }
  }

  static DRAG_THRESHOLD = 6
  static IDLE_MS = 2500

  connect() {
    this.element.addEventListener("scroll", this.wrap, { passive: true })
    this.element.addEventListener("wheel", this.touched, { passive: true })
    this.element.addEventListener("touchstart", this.touched, { passive: true })
    this.element.addEventListener("touchmove", this.touched, { passive: true })
    this.element.addEventListener("pointerenter", this.hold)
    this.element.addEventListener("pointerleave", this.unhold)
    this.element.addEventListener("focusin", this.hold)
    this.element.addEventListener("focusout", this.unhold)
    this.element.addEventListener("pointerdown", this.dragStart)
    this.element.addEventListener("pointermove", this.dragMove)
    this.element.addEventListener("pointerup", this.dragEnd)
    this.element.addEventListener("pointercancel", this.dragEnd)
    this.element.addEventListener("click", this.swallowClick, true)

    this.held = false
    this.idleUntil = 0
    if (!reducedMotion()) this.frame = requestAnimationFrame(this.tick)
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    this.element.removeEventListener("scroll", this.wrap)
    this.element.removeEventListener("wheel", this.touched)
    this.element.removeEventListener("touchstart", this.touched)
    this.element.removeEventListener("touchmove", this.touched)
    this.element.removeEventListener("pointerenter", this.hold)
    this.element.removeEventListener("pointerleave", this.unhold)
    this.element.removeEventListener("focusin", this.hold)
    this.element.removeEventListener("focusout", this.unhold)
    this.element.removeEventListener("pointerdown", this.dragStart)
    this.element.removeEventListener("pointermove", this.dragMove)
    this.element.removeEventListener("pointerup", this.dragEnd)
    this.element.removeEventListener("pointercancel", this.dragEnd)
    this.element.removeEventListener("click", this.swallowClick, true)
  }

  tick = (now) => {
    this.frame = requestAnimationFrame(this.tick)

    const last = this.last ?? now
    this.last = now
    if (this.held || this.drag || now < this.idleUntil || document.hidden) return

    this.element.scrollLeft += this.speedValue * (now - last) / 1000
  }

  wrap = () => {
    const half = this.element.scrollWidth / 2
    if (half <= 0) return

    if (this.element.scrollLeft >= half) this.element.scrollLeft -= half
    else if (this.element.scrollLeft <= 0) this.element.scrollLeft += half
  }

  touched = () => {
    this.idleUntil = performance.now() + this.constructor.IDLE_MS
  }

  hold = () => { this.held = true }

  unhold = () => {
    this.held = false
    this.touched()
  }

  dragStart = (event) => {
    if (event.pointerType !== "mouse" || event.button !== 0) return

    this.swallowNextClick = false
    this.drag = { id: event.pointerId, x: event.clientX, start: this.element.scrollLeft, moved: false }
  }

  dragMove = (event) => {
    if (!this.drag || event.pointerId !== this.drag.id) return

    const dx = event.clientX - this.drag.x
    if (!this.drag.moved && Math.abs(dx) < this.constructor.DRAG_THRESHOLD) return

    if (!this.drag.moved) {
      this.drag.moved = true
      this.element.setPointerCapture(event.pointerId)
      this.element.classList.add("is-dragging")
    }
    this.element.scrollLeft = this.drag.start - dx
  }

  dragEnd = (event) => {
    if (!this.drag || event.pointerId !== this.drag.id) return

    const moved = this.drag.moved
    this.drag = null
    this.element.classList.remove("is-dragging")
    if (moved) {
      this.swallowNextClick = true
      this.touched()
    }
  }

  swallowClick = (event) => {
    if (!this.swallowNextClick) return

    this.swallowNextClick = false
    event.preventDefault()
    event.stopPropagation()
  }
}
