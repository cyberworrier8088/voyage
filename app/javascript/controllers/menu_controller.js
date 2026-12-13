import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, chosen, choose, volume, setVolume } from "settings"
import { press } from "sound"

const SHEET = window.matchMedia("(width < 40rem)")
const SHEET_CLOSE_DISTANCE = 80

export default class extends Controller {
  static targets = ["panel", "button", "dot", "switch", "count", "volume", "volumeLabel"]
  static values = { readUrl: String }

  connect() {
    this.open = null
    this.syncSwitches()
    document.addEventListener("keydown", this.onKeydown)
    document.addEventListener("click", this.onDocumentClick)
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("click", this.onDocumentClick)
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
  }

  onSettingsChanged = () => this.syncSwitches()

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
    const pinned = Number(this.countTarget.dataset.pinned || 0)
    if (Number(this.countTarget.textContent) <= pinned) return
    this.countTarget.textContent = pinned
    this.countTarget.hidden = pinned === 0
    fetch(this.readUrlValue, {
      method: "POST",
      credentials: "same-origin",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    }).catch(() => {})
  }

  // Hiding a panel that holds focus drops it to body, so focus goes back to the panel's button.
  close() {
    const button = this.buttonTargets.find((candidate) => candidate.dataset.panel === this.open)
    const inside = this.panelTargets.some((panel) => panel.contains(document.activeElement))
    this.show(null)
    if (inside) button?.focus()
  }

  // On phones the panels are bottom sheets, closed by dragging them down from the top of their scroll.
  dragStart(event) {
    if (!SHEET.matches || event.touches.length > 1 || event.target.closest("input, select, textarea")) return
    const scroller = event.target.closest(".plate-scroll")
    if (scroller?.scrollTop > 0) return

    this.drag = { panel: event.currentTarget, scroller, startY: event.touches[0].clientY, dy: 0 }
  }

  dragMove(event) {
    if (!this.drag) return
    if (this.drag.scroller?.scrollTop > 0) return this.dragEnd()

    this.drag.dy = Math.max(0, event.touches[0].clientY - this.drag.startY)
    if (this.drag.dy > 0 && event.cancelable) event.preventDefault()
    this.drag.panel.style.translate = `0 ${this.drag.dy}px`
  }

  dragEnd() {
    if (!this.drag) return

    const { panel, dy } = this.drag
    this.drag = null
    panel.style.translate = ""
    if (dy > SHEET_CLOSE_DISTANCE) this.close()
  }

  show(name) {
    this.open = name

    this.panelTargets.forEach((panel) => {
      panel.hidden = panel.dataset.panel !== name
    })

    this.buttonTargets.forEach((button) => {
      button.setAttribute("aria-expanded", String(button.dataset.panel === name))
    })

    this.openPanel?.focus({ preventScroll: true })
  }

  get openPanel() {
    return this.panelTargets.find((panel) => panel.dataset.panel === this.open)
  }

  keepTabInside(event) {
    const panel = this.openPanel
    const stops = [...panel.querySelectorAll("a[href], button, input, select, textarea, [tabindex]:not([tabindex='-1'])")]
      .filter((stop) => !stop.disabled && stop.getClientRects().length > 0)
    const here = document.activeElement
    const edge = event.shiftKey ? stops[0] : stops.at(-1)
    if (panel.contains(here) && here !== panel && here !== edge) return

    event.preventDefault()
    const next = (event.shiftKey ? stops.at(-1) : stops[0]) ?? panel
    next.focus()
  }

  onKeydown = (event) => {
    if (!this.open) return
    if (event.key === "Tab") return this.keepTabInside(event)
    if (event.key !== "Escape") return
    const button = this.buttonTargets.find((candidate) => candidate.dataset.panel === this.open)
    this.close()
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
