import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["aside", "stage", "controls"]
  static OPEN = "overview--explored"

  enterFromMap(event) {
    if (event.target.closest("a, button")) return
    if (this.open) return
    this.enter()
  }

  enter() {
    this.open = true
    this.element.classList.add(this.constructor.OPEN)
    this.asideTargets.forEach(aside => { aside.inert = true })
    this.controlsTarget.hidden = false
    this.dispatch("enter")
  }

  leave() {
    if (!this.open) return
    this.open = false
    this.element.classList.remove(this.constructor.OPEN)
    this.asideTargets.forEach(aside => { aside.inert = false })
    this.controlsTarget.hidden = true
    this.dispatch("leave")
  }

  disconnect() {
    this.leave()
  }
}
