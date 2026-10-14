import { Controller } from "@hotwired/stimulus"

// On the home page, Map closes the journal without a page load.
export default class extends Controller {
  static targets = ["item"]

  map(event) {
    event.preventDefault()
    this.dispatch("map")
  }

  sync(event) {
    const open = event.detail.open

    this.itemTargets.forEach((item) => {
      if (item.dataset.page !== "map") return

      item.classList.toggle("is-here", !open)
      if (open) item.removeAttribute("aria-current")
      else item.setAttribute("aria-current", "page")
    })
  }
}
