import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["mark"]

  connect() {
    if (!("IntersectionObserver" in window)) return this.markTargets.forEach(mark => mark.classList.add("is-seen"))
    this.observer = new IntersectionObserver(entries => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue
        entry.target.classList.add("is-seen")
        this.observer.unobserve(entry.target)
      }
    }, { threshold: 0.9 })
    this.markTargets.forEach(mark => this.observer.observe(mark))
  }

  disconnect() {
    this.observer?.disconnect()
  }
}
