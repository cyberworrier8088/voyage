import { Controller } from "@hotwired/stimulus"

// One row of tabs over a stack of panels, both already in the page: the review
// sidebar's ships, the shop's shelves. Nothing is fetched, because a request
// per tab would be a request for what the page already has.
//
// A tab and the panel it opens are paired by a data attribute on both, and
// `key` is which one — `data-ship` on the review sidebar, `data-kind` in the
// shop. It has a default so the sidebar, which was here first, says nothing.
// Getting this wrong is silent: no panel matches, so every one of them hides
// and the tabs look dead.
export default class extends Controller {
  static targets = ["tab", "panel"]
  static values = {
    key: { type: String, default: "ship" },
    // The name of a tab that opens every panel at once, for a row that has an
    // "all" alongside its shelves. Empty means there is no such tab, which is
    // the review sidebar: a ship is one ship or another.
    all: String
  }

  // The tabs arrive with one already marked, so the roving tabindex is set
  // from the markup rather than assumed to start on the first.
  connect() {
    this.#roving()
  }

  select(event) {
    this.#show(this.#name(event.currentTarget))
  }

  // Arrow keys walk the row and open what they land on, Home and End jump to
  // the ends. Without this a row of tabs is a row of buttons: reachable, but
  // every one of them a separate stop on the way to the panel.
  move(event) {
    const last = this.tabTargets.length - 1
    const here = this.tabTargets.indexOf(event.currentTarget)
    if (here === -1) return

    const wanted = {
      ArrowRight: here === last ? 0 : here + 1,
      ArrowLeft: here === 0 ? last : here - 1,
      Home: 0,
      End: last
    }[event.key]
    if (wanted === undefined) return

    event.preventDefault()
    const tab = this.tabTargets[wanted]
    this.#show(this.#name(tab))
    tab.focus()
  }

  #show(name) {
    const everything = this.hasAllValue && this.allValue !== "" && name === this.allValue

    this.panelTargets.forEach((panel) => {
      panel.hidden = !everything && this.#name(panel) !== name
    })

    this.tabTargets.forEach((tab) => {
      const current = this.#name(tab) === name
      tab.setAttribute("aria-selected", current)
      tab.classList.toggle("is-current", current)
    })

    this.#roving()
  }

  // Only the open tab is a tab stop. Tab reaches the row, the arrows move
  // inside it, and Tab again leaves for the panel rather than walking through
  // every shelf on the way.
  #roving() {
    this.tabTargets.forEach((tab) => {
      tab.tabIndex = tab.getAttribute("aria-selected") === "true" ? 0 : -1
    })
  }

  #name(element) {
    return element.dataset[this.keyValue]
  }
}
