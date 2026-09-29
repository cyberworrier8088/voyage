import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["status"]

  mark(event) {
    if (!this.hasStatusTarget || !this.element.contains(event.target)) return
    this.statusTarget.hidden = false
  }
}
