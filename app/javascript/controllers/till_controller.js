import { Controller } from "@hotwired/stimulus"

// The till's running total. The server re-checks everything; this is only so
// the number on the button moves while you decide, rather than surprising you
// after.
export default class extends Controller {
  static targets = ["qty", "total", "count"]
  static values = { unit: Number, gems: Number }

  total() {
    const many = Math.max(1, this.qtyTarget.valueAsNumber || 1)
    const coins = many * this.unitValue
    const parts = [`${coins.toLocaleString()} coin${coins === 1 ? "" : "s"}`]

    const gems = many * this.gemsValue
    if (gems > 0) parts.push(`${gems.toLocaleString()} gem${gems === 1 ? "" : "s"}`)

    // Purchase button + confirmation dialog both show this.
    this.totalTargets.forEach((el) => (el.textContent = parts.join(" and ")))
    this.countTargets.forEach((el) => (el.textContent = many.toLocaleString()))
  }
}
