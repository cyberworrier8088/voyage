import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["entry", "toggle", "count", "empty"]
  static values = { groups: Object }

  connect() {
    this.filter()
  }

  filter() {
    const shown = new Set()
    this.toggleTargets.forEach((toggle) => {
      if (!toggle.checked) return
      const kinds = this.groupsValue[toggle.dataset.group] || []
      kinds.forEach((kind) => shown.add(kind))
    })

    let hidden = 0
    this.entryTargets.forEach((entry) => {
      entry.hidden = !shown.has(entry.dataset.kind)
      if (entry.hidden) hidden += 1
    })

    if (this.hasCountTarget) {
      this.countTarget.textContent = hidden > 0 ? `${hidden} hidden` : ""
    }
    if (this.hasEmptyTarget) {
      this.emptyTarget.hidden = hidden < this.entryTargets.length
    }
  }
}
