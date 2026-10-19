import { Controller } from "@hotwired/stimulus"

// Lives on the announcements <dialog>. Items are newest first; `index` is the one showing.
export default class extends Controller {
  static targets = ["item", "older", "newer", "count", "board"]
  static values = { open: Boolean, readUrl: String }

  connect() {
    this.index = 0
    this.sync()
    if (!this.openValue) return

    // Cleared so a Turbo cache restore of this page doesn't show it a second time.
    this.openValue = false
    this.open()
  }

  open() {
    if (this.element.open) return

    this.element.showModal()
    this.markRead()
  }

  older() {
    this.step(1)
  }

  newer() {
    this.step(-1)
  }

  step(by) {
    const next = this.index + by
    if (next < 0 || next >= this.itemTargets.length) return

    this.index = next
    this.sync()
    this.boardTarget.scrollTo({ top: 0 })
  }

  sync() {
    this.itemTargets.forEach((item, i) => { item.hidden = i !== this.index })
    if (this.hasOlderTarget) this.olderTarget.disabled = this.index >= this.itemTargets.length - 1
    if (this.hasNewerTarget) this.newerTarget.disabled = this.index === 0
    if (this.hasCountTarget) this.countTarget.textContent = `${this.index + 1}/${this.itemTargets.length}`
  }

  // Marked on open, not close: a navigation away mid-read would otherwise reopen it next visit.
  markRead() {
    if (!this.readUrlValue) return

    this.dispatch("read")
    fetch(this.readUrlValue, {
      method: "POST",
      credentials: "same-origin",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    }).catch(() => {})
  }
}
