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

    // Only when the item asks for them, which is nearly never: "and 0 gems" on
    // every other item in the shop teaches nobody anything.
    const gems = many * this.gemsValue
    if (gems > 0) parts.push(`${gems.toLocaleString()} gem${gems === 1 ? "" : "s"}`)

    // Two copies of the number: one by the Purchase button, one in the
    // confirmation dialog.
    this.totalTargets.forEach((el) => (el.textContent = parts.join(" and ")))

    // The quantity in the region step's shipping line, kept in step with the
    // field rather than frozen at the value it held when the dialog opened.
    this.countTargets.forEach((el) => (el.textContent = many.toLocaleString()))
  }
}
