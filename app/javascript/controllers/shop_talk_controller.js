import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["keeper", "met"]

  connect() {
    this.element.dataset.quiet = ""
  }

  open() {
    delete this.element.dataset.quiet
    this.keeperTarget.setAttribute("aria-expanded", "true")
  }

  // Capture phase: the scene stops a choice's click from bubbling.
  answer(event) {
    if (!this.hasMetTarget || !event.target.closest(".choice")) return

    this.metTarget.requestSubmit()
    this.metTarget.remove()
  }
}
