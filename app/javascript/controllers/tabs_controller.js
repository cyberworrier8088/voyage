import { Controller } from "@hotwired/stimulus"

// One row of tabs over a stack of panels already in the page — nothing is
// fetched. Tab and panel are paired by a data attribute named by `key`
// (`data-ship` for the review sidebar, `data-kind` for the shop; defaults to
// "ship"). A mismatched key fails silently: no panel matches, all hide.
export default class extends Controller {
  static targets = ["tab", "panel"]
  static values = {
    key: { type: String, default: "ship" }
  }

  connect() {
    this.#roving()
  }

  select(event) {
    this.#show(this.#name(event.currentTarget))
  }

  // Arrow keys walk the row, Home/End jump to the ends — standard tablist keyboard behavior.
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
    this.panelTargets.forEach((panel) => {
      panel.hidden = this.#name(panel) !== name
    })

    this.tabTargets.forEach((tab) => {
      const current = this.#name(tab) === name
      tab.setAttribute("aria-selected", current)
      tab.classList.toggle("is-current", current)
    })

    this.#roving()
  }

  // Roving tabindex: only the open tab is a Tab stop; arrows move within the row.
  #roving() {
    this.tabTargets.forEach((tab) => {
      tab.tabIndex = tab.getAttribute("aria-selected") === "true" ? 0 : -1
    })
  }

  #name(element) {
    return element.dataset[this.keyValue]
  }
}
