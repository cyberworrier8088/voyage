import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["keeper", "met", "template"]

  connect() {
    this.element.dataset.quiet = ""
  }

  // A scene kept in a <template> starts only once it is opened.
  open() {
    if (this.hasTemplateTarget) this.templateTarget.replaceWith(this.templateTarget.content)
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
