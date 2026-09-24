import { Controller } from "@hotwired/stimulus"
import { SETTINGS, chosen, choose, read, write, volume, setVolume } from "settings"
import { press } from "sound"

export default class extends Controller {
  static targets = ["panel", "button", "dot", "switch", "count", "volume", "volumeLabel"]
  static values = {
    notesStamp: String,
    readUrl: String
  }

  static SEEN_KEY = "keep:notes-seen"

  connect() {
    this.open = null
    this.syncDot()
    this.syncSwitches()
    this.announceNotes()
    document.addEventListener("keydown", this.onKeydown)
    document.addEventListener("click", this.onDocumentClick)
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("click", this.onDocumentClick)
  }

  toggle(event) {
    event.preventDefault()
    const name = event.params.panel
    this.show(this.open === name ? null : name)
    if (this.open === "notes") this.markNotesSeen()
    if (this.open === "alerts") this.markAlertsRead()
  }

  markAlertsRead() {
    if (!this.hasCountTarget || this.countTarget.hidden || !this.readUrlValue) return
    this.countTarget.hidden = true
    fetch(this.readUrlValue, {
      method: "POST",
      credentials: "same-origin",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    }).catch(() => {})
  }

  close() {
    this.show(null)
  }

  show(name) {
    this.open = name

    this.panelTargets.forEach((panel) => {
      panel.hidden = panel.dataset.panel !== name
    })

    this.buttonTargets.forEach((button) => {
      button.setAttribute("aria-expanded", String(button.dataset.panel === name))
    })
  }

  onKeydown = (event) => {
    if (event.key !== "Escape" || !this.open) return
    const button = this.buttonTargets.find((candidate) => candidate.dataset.panel === this.open)
    this.close()
    // Escape should not strand focus inside a panel that no longer exists.
    button?.focus()
  }

  onDocumentClick = (event) => {
    if (!this.open || this.element.contains(event.target)) return
    this.close()
  }

  get notesUnread() {
    return !!this.notesStampValue && read(this.constructor.SEEN_KEY) !== this.notesStampValue
  }

  syncDot() {
    if (!this.hasDotTarget) return
    this.dotTarget.hidden = !this.notesUnread
  }

  // Marks seen before opening: since Turbo reconnects this controller on every nav, marking
  // after would reopen the panel on every page if storage can't persist the seen stamp.
  announceNotes() {
    if (!this.notesUnread) return

    this.markNotesSeen()
    if (this.notesUnread) return

    this.show("notes")
  }

  markNotesSeen() {
    write(this.constructor.SEEN_KEY, this.notesStampValue)
    this.syncDot()
  }

  toggleSetting(event) {
    const key = SETTINGS[event.params.setting]
    if (!key) return

    const on = event.currentTarget.checked
    choose(key, on)

    if (key !== SETTINGS.sound) return

    // Switching sound back on from a slider left at zero would otherwise stay silent.
    if (on && volume() === 0) setVolume(1)
    this.syncVolume()
  }

  // Reflects the stored setting, not the effective behavior, or the box would lie once
  // `prefers-reduced-motion` changes.
  syncSwitches() {
    this.switchTargets.forEach((box) => {
      const key = SETTINGS[box.dataset.menuSettingParam]
      if (key) box.checked = chosen(key)
    })

    this.syncVolume()
  }

  syncVolume() {
    if (!this.hasVolumeTarget) return

    const percent = Math.round(volume() * 100)
    this.volumeTarget.value = percent
    if (this.hasVolumeLabelTarget) this.volumeLabelTarget.textContent = `${percent}%`
  }

  setVolume(event) {
    setVolume(Number(event.currentTarget.value) / 100)

    const soundSwitch = this.switchTargets.find((box) => box.dataset.menuSettingParam === "sound")
    if (soundSwitch) soundSwitch.checked = chosen(SETTINGS.sound)
    this.syncVolume()
  }

  // Fires once the drag ends, so the click is heard at the level just chosen.
  previewVolume() {
    press()
  }
}
