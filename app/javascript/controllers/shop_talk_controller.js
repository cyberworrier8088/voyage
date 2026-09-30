import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["keeper"]

  connect() {
    this.element.dataset.quiet = ""
  }

  open() {
    delete this.element.dataset.quiet
    this.keeperTarget.setAttribute("aria-expanded", "true")
  }
}
