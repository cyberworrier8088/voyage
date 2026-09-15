import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["launch", "panel", "alert"]
  static values = { key: String }

  connect() {
    if (this.seen()) this.alertTarget.hidden = true
    this.onKey = (event) => { if (event.key === "Escape") this.close() }
    this.panelTarget.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    this.panelTarget.removeEventListener("keydown", this.onKey)
  }

  open() {
    this.panelTarget.hidden = false
    this.launchTarget.setAttribute("aria-expanded", "true")
    this.launchTarget.hidden = true
    this.alertTarget.hidden = true
    this.remember()
    const stage = this.panelTarget.querySelector(".shop-stage") || this.panelTarget
    const first = stage.querySelector(".scene__caret, .choice, button, [href], input") ||
      this.panelTarget.querySelector("button")
    ;(first || this.panelTarget).focus()
  }

  close() {
    this.panelTarget.hidden = true
    this.launchTarget.hidden = false
    this.launchTarget.setAttribute("aria-expanded", "false")
    this.launchTarget.focus()
  }

  seen() {
    try { return sessionStorage.getItem(`dock:${this.keyValue}`) === "1" } catch { return false }
  }

  remember() {
    try { sessionStorage.setItem(`dock:${this.keyValue}`, "1") } catch {}
  }
}
