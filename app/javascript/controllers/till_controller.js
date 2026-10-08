import { Controller } from "@hotwired/stimulus"

// The server re-checks everything; this total is only a preview.
export default class extends Controller {
  static targets = ["qty", "total", "count", "extra"]
  static values = { unit: Number, gems: Number }

  less() { this.step(-1) }

  more() { this.step(1) }

  step(by) {
    const max = Number(this.qtyTarget.max) || Infinity
    this.qtyTarget.value = Math.min(max, Math.max(1, this.many + by))
    this.total()
  }

  get many() {
    return Math.max(1, this.qtyTarget.valueAsNumber || 1)
  }

  total() {
    const many = this.many
    const coins = many * this.unitValue
    const parts = [`${coins.toLocaleString()} coin${coins === 1 ? "" : "s"}`]

    const gems = many * this.gemsValue
    if (gems > 0) parts.push(`${gems.toLocaleString()} gem${gems === 1 ? "" : "s"}`)

    this.totalTargets.forEach((el) => (el.textContent = parts.join(" and ")))
    this.countTargets.forEach((el) => (el.textContent = many.toLocaleString()))
    this.extraTargets.forEach((el) => (el.textContent = many > 1 ? `· ${parts.join(" and ")}` : ""))
  }
}
