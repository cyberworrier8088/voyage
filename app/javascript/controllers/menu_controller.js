import { Controller } from "@hotwired/stimulus"
import { SETTINGS, chosen, choose, read, write } from "settings"

// Controls the top-right glyph buttons and the account pill's panels. One
// controller for all of them since they're mutually exclusive — opening one
// must close the others, which requires a single object tracking all of them.
export default class extends Controller {
  static targets = ["panel", "button", "dot", "switch"]
  static values = {
    // When the notes were last published; compared to what this browser has
    // seen (SEEN_KEY) to decide whether the bell shows a dot.
    notesStamp: String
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

  // --- Panels ------------------------------------------------------------

  toggle(event) {
    event.preventDefault()
    const name = event.params.panel
    this.show(this.open === name ? null : name)
    if (this.open === "notes") this.markNotesSeen()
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

  // --- The notice dot ----------------------------------------------------

  // True when the notes stamp has moved since this browser last saw it
  // (stamp only changes when an admin edits the notes).
  get notesUnread() {
    return !!this.notesStampValue && read(this.constructor.SEEN_KEY) !== this.notesStampValue
  }

  syncDot() {
    if (!this.hasDotTarget) return
    this.dotTarget.hidden = !this.notesUnread
  }

  // Auto-opens the panel on the first page load after notes publish. Marks
  // seen before opening (not after): every Turbo nav reconnects this
  // controller, so if storage can't persist the seen stamp, this avoids
  // reopening the panel on every page — the dot alone carries the news then.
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

  // --- Settings ----------------------------------------------------------

  // Only writes the choice via `choose`; listening controllers (hearth,
  // curtain, etc.) react on their own — this doesn't know they exist.
  toggleSetting(event) {
    const key = SETTINGS[event.params.setting]
    if (!key) return

    choose(key, event.currentTarget.checked)
  }

  // Reflects the stored setting, not the effective behavior — a box that
  // unticks itself for `prefers-reduced-motion` would lie once that changes.
  syncSwitches() {
    this.switchTargets.forEach((box) => {
      const key = SETTINGS[box.dataset.menuSettingParam]
      if (key) box.checked = chosen(key)
    })
  }
}
