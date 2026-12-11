import { Controller } from "@hotwired/stimulus"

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
    const index = this.dotTargets.indexOf(event.currentTarget)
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
