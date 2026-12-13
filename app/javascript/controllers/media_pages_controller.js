import { Controller } from "@hotwired/stimulus"

const DRAG_THRESHOLD = 6
const PAGE_FRACTION = 0.15

export default class extends Controller {
  static targets = ["track", "dot"]

  disconnect() {
    cancelAnimationFrame(this.frame)
  }

  sync() {
    cancelAnimationFrame(this.frame)
    this.frame = requestAnimationFrame(() => this.#mark(this.#current()))
  }

  go(event) {
    this.#show(this.dotTargets.indexOf(event.currentTarget))
  }

  // Touch and trackpads scroll the track natively; a mouse needs dragging added.
  press(event) {
    if (event.pointerType !== "mouse" || event.button !== 0 || event.target.closest("video, button, a, input")) return

    this.swallowClick = false
    this.drag = { id: event.pointerId, x: event.clientX, start: this.trackTarget.scrollLeft, index: this.#current(), moved: false }
  }

  move(event) {
    if (!this.drag || event.pointerId !== this.drag.id) return

    const dx = event.clientX - this.drag.x
    if (!this.drag.moved && Math.abs(dx) < DRAG_THRESHOLD) return

    if (!this.drag.moved) {
      this.drag.moved = true
      this.trackTarget.setPointerCapture(event.pointerId)
      this.trackTarget.classList.add("is-dragging")
    }
    this.trackTarget.scrollLeft = this.drag.start - dx
  }

  release(event) {
    if (!this.drag || event.pointerId !== this.drag.id) return

    const { moved, index, x } = this.drag
    this.drag = null
    if (!moved) return

    this.swallowClick = true
    this.trackTarget.classList.remove("is-dragging")
    if (event.type === "pointercancel") return this.#show(this.#current())

    const dx = event.clientX - x
    const flick = Math.abs(dx) > this.trackTarget.clientWidth * PAGE_FRACTION ? -Math.sign(dx) : 0
    this.#show(Math.max(0, Math.min(this.#pages().length - 1, index + flick)))
  }

  blockNativeDrag(event) {
    event.preventDefault()
  }

  swallow(event) {
    if (!this.swallowClick) return

    this.swallowClick = false
    event.preventDefault()
    event.stopPropagation()
  }

  #show(index) {
    const page = this.#pages()[index]
    if (!page) return

    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.trackTarget.scrollTo({ left: page.offsetLeft - this.#pages()[0].offsetLeft, behavior: reduce ? "auto" : "smooth" })
    this.#mark(index)
  }

  #pages() {
    return Array.from(this.trackTarget.children)
  }

  #current() {
    const pages = this.#pages()
    const origin = pages[0].offsetLeft
    const left = this.trackTarget.scrollLeft
    let best = 0
    pages.forEach((page, index) => {
      if (Math.abs(page.offsetLeft - origin - left) < Math.abs(pages[best].offsetLeft - origin - left)) best = index
    })
    return best
  }

  #mark(index) {
    this.dotTargets.forEach((dot, i) => dot.setAttribute("aria-current", i === index ? "true" : "false"))
  }
}
