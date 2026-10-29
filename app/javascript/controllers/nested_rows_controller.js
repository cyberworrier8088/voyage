import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["template", "list"]
  static values = { placeholder: { type: String, default: "NEW_RECORD" } }

  add(event) {
    event.preventDefault()
    const index = `${Date.now()}${Math.floor(Math.random() * 1000)}`
    const html = this.templateTarget.innerHTML.replaceAll(this.placeholderValue, index)
    this.listTarget.insertAdjacentHTML("beforeend", html)
    this.listTarget.lastElementChild?.querySelector("input:not([type=hidden]), select")?.focus()
  }
}
