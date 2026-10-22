import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    if (window.scrollY > 0) return this.show()
    window.addEventListener("scroll", this.show, { once: true, passive: true })
  }

  disconnect() {
    window.removeEventListener("scroll", this.show)
  }

  show = () => this.element.classList.add("is-seen")
}
