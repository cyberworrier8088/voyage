import { Controller } from "@hotwired/stimulus"
import { SETTINGS, enabled } from "settings"

export default class extends Controller {
  static targets = ["spread", "cover", "pages", "tab", "panel"]
  static OPEN = "is-open"
  static INSTANT = "is-instant"
  static FLIP = 340
  static STAGGER = 80
  static MAX_LEAVES = 3

  connect() {
    this.opened = this.element.classList.contains(this.constructor.OPEN)
    this.page = Math.max(0, this.tabTargets.findIndex((tab) => tab.getAttribute("aria-selected") === "true"))
    this.element.classList.add(this.constructor.INSTANT)
    this.sync()
  }

  disconnect() {
    this.leaves?.forEach((leaf) => leaf.remove())
  }

  get animated() {
    return enabled(SETTINGS.transitions)
  }

  open({ instant = false, focus = true } = {}) {
    if (this.opened) return

    this.opened = true
    this.element.classList.toggle(this.constructor.INSTANT, instant || !this.animated)
    this.sync()
    if (focus) this.tabTargets[this.page].focus({ preventScroll: true })
  }

  openFromCover(event) {
    this.open({ instant: this.fromKeyboard(event) })
  }

  close(event) {
    if (!this.opened || this.element.inert) return

    const hadFocus = this.spreadTarget.contains(document.activeElement)
    this.opened = false
    this.element.classList.toggle(this.constructor.INSTANT, this.fromKeyboard(event) || !this.animated)
    this.sync()
    if (hadFocus) this.coverTarget.focus({ preventScroll: true })
  }

  // Runs in the capture phase so a click on the map closes the book instead of opening a region.
  closeFromOutside(event) {
    if (!this.opened || event.detail === 0 || !event.target.closest?.(".overview__stage, .home-book-backdrop")) return

    event.preventDefault()
    event.stopPropagation()
    this.close(event)
  }

  // The tour points at things inside the book, so it asks the book to show that page first.
  reveal(event) {
    const index = this.panelTargets.findIndex((panel) => panel.contains(event.target))
    if (index === -1) return

    this.open({ instant: true, focus: false })
    this.go(index, { animate: false })
  }

  select(event) {
    this.go(this.tabTargets.indexOf(event.currentTarget))
  }

  move(event) {
    const last = this.tabTargets.length - 1
    const here = this.tabTargets.indexOf(event.currentTarget)
    const wanted = {
      ArrowDown: here === last ? 0 : here + 1,
      ArrowRight: here === last ? 0 : here + 1,
      ArrowUp: here === 0 ? last : here - 1,
      ArrowLeft: here === 0 ? last : here - 1,
      Home: 0,
      End: last
    }[event.key]
    if (wanted === undefined) return

    event.preventDefault()
    this.go(wanted, { animate: false })
    this.tabTargets[wanted].focus()
  }

  // A button activated by Enter or Space fires a click with detail 0.
  fromKeyboard(event) {
    return event instanceof KeyboardEvent || event?.detail === 0
  }

  go(to, { animate = this.animated } = {}) {
    if (to === this.page || to < 0) return

    const from = this.page
    this.page = to
    this.tabTargets.forEach((tab, i) => {
      tab.setAttribute("aria-selected", i === to)
      tab.tabIndex = i === to ? 0 : -1
    })

    if (animate && this.opened) return this.flip(from, to)

    this.turn = null
    this.leaves?.forEach((leaf) => leaf.remove())
    this.show(to)
  }

  flip(from, to) {
    const { FLIP, STAGGER, MAX_LEAVES } = this.constructor
    const forward = to > from
    const count = Math.min(Math.abs(to - from), MAX_LEAVES)
    const turn = (this.turn = {})
    const angles = forward ? [ "0deg", "-180deg" ] : [ "-180deg", "0deg" ]

    this.leaves?.forEach((leaf) => leaf.remove())
    this.show(to)

    // The old page stays on the half the leaf hasn't covered yet, so the new page only shows where the leaf lifts off it.
    const leaving = this.panelTargets[from]
    leaving.hidden = false
    leaving.inert = true
    leaving.classList.add("is-leaving")
    this.panelTargets[to].classList.add("is-arriving")
    this.pagesTarget.dataset.turn = forward ? "forward" : "back"

    this.leaves = Array.from({ length: count }, () => {
      const leaf = document.createElement("div")
      leaf.className = "home-book__leaf"
      leaf.setAttribute("aria-hidden", "true")
      this.pagesTarget.append(leaf)
      return leaf
    })

    const turning = this.leaves.map((leaf, i) => leaf.animate(
      [ { transform: `rotateY(${angles[0]})` }, { transform: `rotateY(${angles[1]})` } ],
      { duration: FLIP, delay: i * STAGGER, easing: "cubic-bezier(0.45, 0, 0.25, 1)", fill: "both" }
    ).finished)

    Promise.allSettled(turning).then(() => {
      if (this.turn !== turn) return
      this.leaves.forEach((leaf) => leaf.remove())
      this.leaves = []
      this.show(to)
    })
  }

  show(index) {
    delete this.pagesTarget.dataset.turn
    this.panelTargets.forEach((panel, i) => {
      panel.classList.remove("is-leaving", "is-arriving")
      panel.inert = false
      panel.hidden = i !== index
      if (i === index) panel.scrollTop = 0
    })
    this.remember()
  }

  sync() {
    this.element.classList.toggle(this.constructor.OPEN, this.opened)
    this.coverTarget.setAttribute("aria-expanded", this.opened)
    this.spreadTarget.inert = !this.opened
    this.dispatch("toggle", { detail: { open: this.opened } })
    this.remember()
  }

  // Replaces rather than pushes, so turning pages doesn't fill the back button's history.
  remember() {
    const url = new URL(location.href)
    if (this.opened) url.searchParams.set("book", this.tabTargets[this.page].dataset.page)
    else url.searchParams.delete("book")
    if (url.href === location.href) return

    const history = window.Turbo?.navigator.history
    history ? history.replace(url, history.restorationIdentifier) : window.history.replaceState(window.history.state, "", url)
  }
}
