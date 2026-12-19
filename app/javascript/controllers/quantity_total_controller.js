import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["quantity", "total"]
  static values = { price: Number }

  connect() {
    this.update()
  }

  update() {
    const quantity = Math.max(0, Math.floor(Number(this.quantityTarget.value)) || 0)
    this.totalTarget.textContent = (quantity * this.priceValue).toLocaleString("en-US")
  }
}
