import { Controller } from "@hotwired/stimulus"

// The till's running total. The server re-checks everything; this is only so
// the number on the button moves while you decide, rather than surprising you
// after.
export default class extends Controller {
  static targets = ["qty", "total"]
  static values = { unit: Number }

  total() {
    const coins = Math.max(1, this.qtyTarget.valueAsNumber || 1) * this.unitValue
    this.totalTarget.textContent = `${coins.toLocaleString()} coin${coins === 1 ? "" : "s"}`
  }
}
