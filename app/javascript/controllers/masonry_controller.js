import { Controller } from "@hotwired/stimulus"

// Grid rows are a fixed unit; each card spans as many as its height needs, so columns pack without
// losing the left-to-right order a multicol layout would.
export default class extends Controller {
  static values = { row: { type: Number, default: 8 }, gap: { type: Number, default: 16 } }

  connect() {
    this.resizes = new ResizeObserver((entries) => entries.forEach((entry) => this.pack(entry.target)))
    this.additions = new MutationObserver(() => this.observeAll())
    this.additions.observe(this.element, { childList: true, subtree: true })
    this.observeAll()
    this.element.classList.add("is-packed")
  }

  disconnect() {
    this.resizes.disconnect()
    this.additions.disconnect()
    this.element.classList.remove("is-packed")
  }

  observeAll() {
    this.element.querySelectorAll(".feed-card, .project-card, .feed-more, .feed-end").forEach((item) => this.resizes.observe(item))
  }

  pack(item) {
    const height = item.getBoundingClientRect().height
    if (height === 0) return

    item.style.gridRowEnd = `span ${Math.ceil((height + this.gapValue) / this.rowValue)}`
  }
}
