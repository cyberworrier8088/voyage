import { Controller } from "@hotwired/stimulus"
import { SETTINGS, chosen, choose, read, write } from "settings"

// Every panel the app opens over a page: the three glyph buttons in the top-right
// corner, and the account pill in the bottom-right one.
//
// One controller for all of them rather than one per button, because they are
// mutually exclusive: opening the notices has to close the settings, and the
// account has to close both. That is only cheap if a single object knows about
// every one of them, which is also why they are all rendered by
// Ui::SidebarComponent despite standing in different corners. Two components would
// be two controllers that cannot see each other.
export default class extends Controller {
  static targets = ["panel", "button", "dot", "switch"]
  static values = {
    // When the notes were last published. Compared against what this browser
    // has already seen to decide whether the bell wears a dot.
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

  // Notes this browser has not opened yet. The stamp moves only when an admin
  // changes the text, so this is "there is something new", not "you have been
  // here before".
  get notesUnread() {
    return !!this.notesStampValue && read(this.constructor.SEEN_KEY) !== this.notesStampValue
  }

  syncDot() {
    if (!this.hasDotTarget) return
    this.dotTarget.hidden = !this.notesUnread
  }

  // A dot on a button is easy to miss, and notes nobody reads are notes
  // nobody wrote. So the first page load after they are published opens the
  // panel itself, which is also why it is a small panel under the button rather
  // than a modal: it says its piece without blocking the page.
  //
  // Marked seen on onboarding, not on the way out. Every Turbo navigation
  // reconnects this controller, so notes still unread after being shown would
  // reopen the panel on every page the visitor touched.
  announceNotes() {
    if (!this.notesUnread) return

    // Mark first, open second: a browser that cannot keep the seen stamp
    // (storage switched off) would otherwise reopen the panel on every
    // single page load. There, the dot alone carries the news.
    this.markNotesSeen()
    if (this.notesUnread) return

    this.show("notes")
  }

  markNotesSeen() {
    write(this.constructor.SEEN_KEY, this.notesStampValue)
    this.syncDot()
  }

  // --- Settings ----------------------------------------------------------

  // This panel owns the checkboxes and nothing else. Flipping one writes the
  // choice and shouts once; the controller that owns the flourish is the one
  // listening, so nothing here has to know that a hearth or a curtain exists.
  toggleSetting(event) {
    const key = SETTINGS[event.params.setting]
    if (!key) return

    choose(key, event.currentTarget.checked)
  }

  // What is stored, not what will happen: a box that unticks itself because the
  // machine asked for reduced motion is a box lying about what it will do when
  // that setting changes back. The note under the three says so in words.
  syncSwitches() {
    this.switchTargets.forEach((box) => {
      const key = SETTINGS[box.dataset.menuSettingParam]
      if (key) box.checked = chosen(key)
    })
  }
}
