import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["form"]
  static values = { submit: Boolean, poll: Boolean, blocking: Boolean }

  connect() {
    if (this.submitValue && this.hasFormTarget) this.formTarget.requestSubmit()
    if (this.pollValue) this.timer = setTimeout(() => this.element.closest("turbo-frame")?.reload(), 2000)
    const button = document.querySelector("#ship-form [type=submit]")
    if (button) button.disabled = this.blockingValue
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
