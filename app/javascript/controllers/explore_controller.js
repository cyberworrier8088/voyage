import { Controller } from "@hotwired/stimulus"

// The home page has three depths in one document: the cards, the map, and a region's panel over
// the zoomed map. The address and the title follow the depth through Turbo's
// history, so reloads, bookmarks and the back button land on the same view.
export default class extends Controller {
  static targets = ["aside", "stage", "controls", "bar", "panel", "heading"]
  static outlets = ["map-zoom"]
  static values = { focus: String, homeTitle: String }
  static OPEN = "overview--explored"
  static REGION = "overview--region"

  connect() {
    this.depth = "cards"
  }

  // The zoom controller lives inside the stage and connects after this one; the opening depth
  // is applied the moment it is reachable.
  mapZoomOutletConnected() {
    if (this.opened) return
    this.opened = true
    if (this.focusValue) {
      const link = this.linkFor(this.focusValue)
      if (link) return this.focus({ currentTarget: link, initial: true })
    }
    if (new URL(location.href).searchParams.get("view") === "map") this.enter({ animate: false, address: false })
  }

  disconnect() {
    this.reset()
  }

  linkFor(region) {
    return this.element.querySelector(`a.map-region[data-explore-region-param="${region}"]`)
  }

  enterFromMap(event) {
    if (event.target.closest("a, button")) return
    if (this.depth !== "cards") return
    this.enter()
  }

  enter({ animate = true, address = true } = {}) {
    if (this.depth === "cards") this.dispatch("enter")
    this.depth = "map"
    this.region = null
    this.sync()
    document.title = this.homeTitleValue
    if (address) this.address("/home?view=map")
    this.mapZoomOutlet.map(animate)
  }

  focus(event) {
    event.preventDefault?.()
    const link = event.currentTarget
    const { exploreRegionParam: region, exploreFrameParam: frame, exploreNarrowParam: narrow,
            exploreTitleParam: title, exploreBoundsParam: bounds } = link.dataset
    if (this.depth === "cards") this.dispatch("enter")
    this.depth = "region"
    this.region = { id: region, bounds: bounds.split(" ").map(Number), link, title }
    this.opener = link
    this.sync()
    document.title = `${title} · ${this.homeTitleValue.split(" · ").pop()}`
    if (event.initial !== true) this.address(`/map/${region}`)
    this.mapZoomOutlet.focus({ region, frame, narrow, animate: true })
    this.headingTargets.find((h) => h.closest("[data-region]")?.dataset.region === region)?.focus({ preventScroll: true })
  }

  unfocus(event) {
    event?.preventDefault?.()
    if (this.depth !== "region") return
    this.enter()
    this.opener?.focus?.({ preventScroll: true })
  }

  leave() {
    if (this.depth === "cards") return
    this.depth = "cards"
    this.region = null
    this.sync()
    document.title = this.homeTitleValue
    this.address("/home")
    this.mapZoomOutlet.cards()
    this.dispatch("leave")
  }

  escape() {
    if (this.depth === "region") return this.unfocus()
    if (this.depth === "map") this.leave()
  }

  sync() {
    const out = this.depth !== "cards"
    this.element.classList.toggle(this.constructor.OPEN, out)
    this.element.classList.toggle(this.constructor.REGION, this.depth === "region")
    this.asideTargets.forEach((aside) => { aside.inert = out })
    this.controlsTarget.hidden = this.depth !== "map"
    this.barTarget.hidden = !out
    this.panelTargets.forEach((panel) => { panel.hidden = !(this.depth === "region" && panel.dataset.region === this.region?.id) })
  }

  address(path) {
    const url = new URL(path, location.origin)
    if (url.href === location.href) return
    window.Turbo ? window.Turbo.navigator.history.push(url) : history.pushState({}, "", url)
  }

  // Turbo snapshots the page before caching it; a snapshot of a zoomed map would restore wrong.
  reset() {
    this.depth = "cards"
    this.region = null
    this.sync()
  }
}
