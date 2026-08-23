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

  select(event) {
    this.#show(this.#name(event.currentTarget))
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
  }

  #name(element) {
    return element.dataset[this.keyValue]
  }
}
