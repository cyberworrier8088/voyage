import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "hint"]
  static values = { hosts: Array }

  connect() {
    this.update()
  }

  update() {
    const host = this.host(this.inputTarget.value.trim())
    this.hintTarget.hidden = !this.hostsValue.some((entry) => host === entry || host.endsWith(`.${entry}`))
  }

  host(value) {
    for (const candidate of [value, `https://${value}`]) {
      try {
        return new URL(candidate).hostname.toLowerCase()
      } catch {
        continue
      }
    }
    return ""
  }
}
