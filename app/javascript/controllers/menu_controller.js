import { Controller } from "@hotwired/stimulus"

// The front gate's title bar: a row of glyph keys, each opening one panel.
//
// One controller for the whole bar rather than one per key, because the panels
// are mutually exclusive — opening the notices has to close the settings, and
// that is only cheap if a single object knows about all of them.
export default class extends Controller {
  static targets = ["panel", "key", "dot", "hearthToggle"]
  static values = {
    // When the notes were last published. Compared against what this browser
    // has already seen to decide whether the bell wears a dot.
    notesStamp: String
  }

  static SEEN_KEY = "keep:notes-seen"
  static HEARTH_KEY = "keep:hearth"

  connect() {
    this.open = null
    this.syncDot()
    this.syncHearthToggle()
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

    this.keyTargets.forEach((key) => {
      key.setAttribute("aria-expanded", String(key.dataset.panel === name))
    })
  }

  onKeydown = (event) => {
    if (event.key !== "Escape" || !this.open) return
    const key = this.keyTargets.find((candidate) => candidate.dataset.panel === this.open)
    this.close()
    // Escape should not strand focus inside a panel that no longer exists.
    key?.focus()
  }

  onDocumentClick = (event) => {
    if (!this.open || this.element.contains(event.target)) return
    this.close()
  }

  // --- The notice dot ----------------------------------------------------

  syncDot() {
    if (!this.hasDotTarget) return
    this.dotTarget.hidden = !this.notesStampValue || this.read(this.constructor.SEEN_KEY) === this.notesStampValue
  }

  markNotesSeen() {
    this.write(this.constructor.SEEN_KEY, this.notesStampValue)
    this.syncDot()
  }

  // --- Settings ----------------------------------------------------------

  // The hearth reads the same key on connect, so this only has to persist the
  // choice and say that it changed — it never reaches into the fire itself.
  toggleHearth(event) {
    this.write(this.constructor.HEARTH_KEY, event.currentTarget.checked ? "on" : "off")
    window.dispatchEvent(new CustomEvent("keep:settings-changed"))
  }

  syncHearthToggle() {
    if (!this.hasHearthToggleTarget) return
    this.hearthToggleTarget.checked = this.read(this.constructor.HEARTH_KEY) !== "off"
  }

  // --- Storage -----------------------------------------------------------

  // localStorage throws rather than returning null when a browser has storage
  // switched off. Neither of the two things stored here is worth breaking the
  // page over, so both accesses fail quietly and the defaults stand.
  read(key) {
    try {
      return window.localStorage.getItem(key)
    } catch {
      return null
    }
  }

  write(key, value) {
    try {
      window.localStorage.setItem(key, value)
    } catch {
      // Nothing to do — the setting just will not persist.
    }
  }
}
