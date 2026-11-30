import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["item", "all", "count", "submit"]

  connect() {
    this.hints = this.countTargets.map((count) => count.textContent.trim())
    this.update()
  }

  toggleAll() {
    this.itemTargets.forEach((item) => { item.checked = this.allTarget.checked })
    this.update()
  }

  update() {
    const ticked = this.itemTargets.filter((item) => item.checked).length
    this.submitTargets.forEach((button) => { button.disabled = ticked === 0 })
    this.countTargets.forEach((count, index) => {
      count.textContent = ticked === 0 ? this.hints[index] : `${ticked} ticked`
    })
    if (this.hasAllTarget) {
      this.allTarget.checked = ticked > 0 && ticked === this.itemTargets.length
      this.allTarget.indeterminate = ticked > 0 && ticked < this.itemTargets.length
    }
  }
}
