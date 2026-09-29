import { Controller } from "@hotwired/stimulus"
import { SETTINGS, chosen, choose } from "settings"

export default class extends Controller {
  static targets = ["switch"]

  connect() {
    this.switchTargets.forEach((box) => {
      const key = SETTINGS[box.name]
      if (key) box.checked = chosen(key)
    })
  }

  toggle(event) {
    const key = SETTINGS[event.currentTarget.name]
    if (key) choose(key, event.currentTarget.checked)
  }
}
