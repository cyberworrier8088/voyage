import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "item", "empty"]

  itemTargetConnected() {
    this.filter()
  }

  filter() {
    const query = this.inputTarget.value.trim().toLowerCase()

    this.itemTargets.forEach((item) => {
      item.hidden = query !== "" && !item.dataset.name.includes(query)
    })

    this.emptyTargets.forEach((empty) => {
      const panel = empty.closest("[role=tabpanel]")
      empty.hidden = [...panel.querySelectorAll("[data-shop-search-target=item]")].some((item) => !item.hidden)
    })
  }
}
