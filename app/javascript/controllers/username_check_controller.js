import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "note"]
  static values = { url: String }

  static MESSAGES = {
    available: "is free.",
    taken: "is taken.",
    reserved: "is reserved.",
    profane: "isn't allowed.",
    invalid: "needs 2 to 30 letters, digits, hyphens or underscores, starting with a letter or digit."
  }

  static UNCHECKED = "We couldn't check that username. We'll check it again when you continue."

  disconnect() {
    clearTimeout(this.timer)
    this.abort?.abort()
  }

  changed() {
    clearTimeout(this.timer)
    this.abort?.abort()

    const name = this.inputTarget.value.trim().toLowerCase()
    if (name === "") return this.show(null)

    this.timer = setTimeout(() => this.check(name), 300)
  }

  async check(name) {
    this.abort = new AbortController()

    try {
      const response = await fetch(`${this.urlValue}?name=${encodeURIComponent(name)}`, {
        headers: { Accept: "application/json" },
        credentials: "same-origin",
        signal: this.abort.signal
      })
      if (!response.ok) return this.unchecked()

      const result = await response.json()
      if (this.inputTarget.value.trim().toLowerCase() === result.name) this.show(result)
    } catch (error) {
      if (error.name !== "AbortError") this.unchecked()
    }
  }

  // The server checks the name again on submit, so the field is not marked wrong.
  unchecked() {
    this.show(null)
    if (this.hasNoteTarget) this.noteTarget.textContent = this.constructor.UNCHECKED
  }

  show(result) {
    const ok = result === null || result.status === "available"
    this.inputTarget.setAttribute("aria-invalid", ok ? "false" : "true")

    if (!this.hasNoteTarget) return
    this.noteTarget.textContent = result ? `@${result.name} ${this.constructor.MESSAGES[result.status]}` : ""
    this.noteTarget.classList.toggle("field-note--required", !ok)
  }
}
