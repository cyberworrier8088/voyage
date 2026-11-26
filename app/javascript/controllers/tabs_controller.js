import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["tab", "panel"]
  static values = {
    key: { type: String, default: "ship" }
  }

  connect() {
    this.#roving()
    this.#revealHashTarget()
  }

  select(event) {
    this.#show(this.#name(event.currentTarget))
  }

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
      const shown = this.#name(panel) === name
      if (shown && panel.hidden) {
        panel.classList.remove("is-arriving")
        void panel.offsetWidth
        panel.classList.add("is-arriving")
        panel.addEventListener("animationend", () => panel.classList.remove("is-arriving"), { once: true })
      }
      panel.hidden = !shown
    })

    this.tabTargets.forEach((tab) => {
      const current = this.#name(tab) === name
      tab.setAttribute("aria-selected", current)
      tab.classList.toggle("is-current", current)
    })

    this.#roving()
  }

  // The browser can't scroll to an anchor inside a hidden panel, so open that panel first.
  #revealHashTarget() {
    let id
    try { id = decodeURIComponent(window.location.hash.slice(1)) } catch { return }
    // Turbo drops the #anchor from a form redirect, so a redirect names its target in ?show= instead.
    id ||= new URLSearchParams(window.location.search).get("show")
    const target = id && document.getElementById(id)
    const panel = target && this.panelTargets.find((p) => p.contains(target))
    if (!panel) return

    this.#show(this.#name(panel))
    target.scrollIntoView({ block: "center" })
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
