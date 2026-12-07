import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { zones: Object }

  connect() {
    if (this.element.value) return

    let zone
    try {
      zone = Intl.DateTimeFormat().resolvedOptions().timeZone
    } catch {
      return
    }
    const region = this.zonesValue[zone]
    if (region) this.element.value = region
  }
}
