import { Controller } from "@hotwired/stimulus"
import { SETTINGS, chosen, choose, volume, setVolume } from "settings"
import { press } from "sound"

export default class extends Controller {
  static targets = ["panel", "button", "dot", "switch", "count", "volume", "volumeLabel"]
  static values = { readUrl: String }

  connect() {
    this.open = null
    this.syncSwitches()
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
    if (this.open === "alerts") this.markAlertsRead()
  }

  // The announcements dialog lives outside the menu, so it's asked to open by event.
  announcements() {
    this.close()
    this.dispatch("announcements")
  }

  hideDot() {
    if (this.hasDotTarget) this.dotTarget.hidden = true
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
