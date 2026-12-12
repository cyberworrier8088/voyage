import { Controller } from "@hotwired/stimulus"

const INTERVAL = 60_000

// Turbo keeps <body> across navigations, so the path is read on every beat.
export default class extends Controller {
  static values = { url: String }

  connect() {
    this.timer = setInterval(() => this.beat(), INTERVAL)
    this.onVisible = () => { if (this.visible() && Date.now() - (this.last || 0) >= INTERVAL) this.beat() }
    document.addEventListener("visibilitychange", this.onVisible)
    this.beat()
  }

  disconnect() {
    clearInterval(this.timer)
    document.removeEventListener("visibilitychange", this.onVisible)
  }

  stopIfRejected(response) {
    if (response.type === "opaqueredirect" || [401, 403, 422].includes(response.status)) this.disconnect()
  }

  visible() {
    return document.visibilityState === "visible"
  }

  beat() {
    if (!this.visible()) return
    this.last = Date.now()
    const body = new FormData()
    body.append("path", location.pathname)
    fetch(this.urlValue, {
      method: "POST",
      body,
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || "" },
      credentials: "same-origin",
      redirect: "manual",
      keepalive: true
    }).then((response) => this.stopIfRejected(response)).catch(() => {})
  }
}
