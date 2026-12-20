import { Controller } from "@hotwired/stimulus"

// Marks the chosen water area on the launch form's small map. Clicking an area chooses it.
export default class extends Controller {
  static targets = ["select", "area"]

  connect() {
    this.show()
  }

  show() {
    const options = [...this.selectTarget.options]
    this.areaTargets.forEach((area) => {
      area.classList.toggle("is-picked", area.dataset.area === this.selectTarget.value)
      area.classList.toggle("is-full", options.find((option) => option.value === area.dataset.area)?.disabled ?? false)
    })
  }

  pick({ currentTarget }) {
    if (currentTarget.classList.contains("is-full")) return
    this.selectTarget.value = currentTarget.dataset.area
    this.show()
  }
}
