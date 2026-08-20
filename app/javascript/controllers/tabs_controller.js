import { Controller } from "@hotwired/stimulus"

// The sidebar's ships. One tab per time the submission was handed in, and the
// newest is the one a reviewer is deciding, so it is the one that starts open.
//
// Everything is already in the page: the older ships are a few lines each, and
// a request per tab would be a request to say what a reviewer already fetched.
export default class extends Controller {
  static targets = ["tab", "panel"]

  select(event) {
    this.#show(event.currentTarget.dataset.ship)
  }

  #show(name) {
    this.panelTargets.forEach((panel) => {
      panel.hidden = panel.dataset.ship !== name
    })

    this.tabTargets.forEach((tab) => {
      const current = tab.dataset.ship === name
      tab.setAttribute("aria-selected", current)
      tab.classList.toggle("is-current", current)
    })
  }
}
