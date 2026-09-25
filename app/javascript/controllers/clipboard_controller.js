import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["source", "status"]
  static values = { done: { type: String, default: "Copied" } }

  copy() {
    const text = this.sourceTarget.innerText.trim()

    navigator.clipboard.writeText(text)
      .then(() => this.#say(this.doneValue))
      .catch(() => this.#say("Copy failed. Select the text and copy it by hand."))
  }

  #say(message) {
    if (!this.hasStatusTarget) return

    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 4000)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
