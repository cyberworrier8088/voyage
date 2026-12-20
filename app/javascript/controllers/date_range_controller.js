import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dates"]

  toggle(event) {
    const custom = event.currentTarget.value === "custom"

    this.datesTargets.forEach((field) => {
      field.hidden = !custom
      field.querySelector("input").disabled = !custom
    })
  }
}
