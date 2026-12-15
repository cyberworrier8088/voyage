import { Controller } from "@hotwired/stimulus"
import { ambience, silence } from "sound"
import { SETTINGS, enabled } from "settings"

// The home page has two depths in one document: the map, and a region's panel over the zoomed
// map. The address and the title follow the depth through Turbo's history, so reloads, bookmarks
// and the back button land on the same view.
export default class extends Controller {
  static targets = ["aside", "stage", "controls", "bar", "panel", "heading", "title"]
  static outlets = ["map-zoom"]
  static values = { focus: String, homeTitle: String }
  static OPEN = "overview--explored"
  static REGION = "overview--region"
  static ART_READY = "overview--art-ready"
  static ART_INSTANT = "overview--art-instant"
  static ART_CACHED_MS = 100

  connect() {
    this.depth = null
    this.#revealArt()
  }

  // Loads through new Image(), not the <image> elements: an SVG <image> has no `complete`, so a
  // load listener added here would miss one that had already finished.
  #revealArt() {
    const { ART_READY, ART_INSTANT } = this.constructor
    if (this.element.classList.contains(ART_READY)) return

    const started = performance.now()
    const hrefs = new Set(Array.from(this.element.querySelectorAll(".map-stage__zoom image[href]"),
                                     (image) => image.getAttribute("href")))
    const loads = Array.from(hrefs, (href) => new Promise((resolve) => {
      const image = new Image()
      image.onload = image.onerror = resolve
      image.src = href
    }))
    Promise.all(loads).then(() => {
      const cached = performance.now() - started < this.constructor.ART_CACHED_MS
      // Past the CSS time limit the stage is already visible, and a fade would hide it again first.
      const stage = this.element.querySelector(".map-stage__zoom")
      const shown = stage && getComputedStyle(stage).opacity !== "0"
      this.element.classList.toggle(ART_INSTANT, cached || shown || !enabled(SETTINGS.transitions))
      this.element.classList.add(ART_READY)
    })
    this.element.addEventListener("animationend", this.artShown)
  }

  // Without this the fade replays whenever the stage is inserted or displayed again, as on a Turbo cache restore.
  artShown = (event) => {
    if (event.animationName === "map-art-in") this.element.classList.add(this.constructor.ART_INSTANT)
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
    this.enter({ animate: false, address: false })
  }

  disconnect() {
    this.element.removeEventListener("animationend", this.artShown)
    this.reset()
    silence({ fade: true })
  }

  linkFor(region) {
    return this.element.querySelector(`a[data-explore-region-param="${region}"]`)
  }

  enter({ animate = true, address = true } = {}) {
    if (this.depth === null) this.dispatch("enter")
    this.depth = "map"
    this.region = null
    this.sync()
    ambience("waves")
    document.title = this.homeTitleValue
    if (this.hasTitleTarget) this.titleTarget.textContent = this.titleTarget.dataset.home
    if (address) this.address("/home")
    this.mapZoomOutlet.map(animate)
  }

  // Turbo reads .href on every a[href] in the click path, which throws on SVG anchors.
  focus(event) {
    event.preventDefault?.()
    event.stopPropagation?.()
    const link = event.currentTarget
    const { exploreRegionParam: region, exploreFrameParam: frame, exploreNarrowParam: narrow,
            exploreTitleParam: title, exploreBoundsParam: bounds } = link.dataset
    if (this.depth === "region" && this.region?.id === region) return
    if (this.depth === null) this.dispatch("enter")
    this.depth = "region"
    this.region = { id: region, bounds: bounds.split(" ").map(Number), link, title }
    this.opener = link
    this.sync()
    ambience("lightwaves")
    document.title = `${title} · ${this.homeTitleValue.split(" · ").pop()}`
    if (this.hasTitleTarget) this.titleTarget.textContent = title
    if (event.initial !== true) this.address(`/map/${region}`)
    this.mapZoomOutlet.focus({ region, frame, narrow, bounds: this.region.bounds, animate: true })
    this.headingTargets.find((h) => h.closest("[data-region]")?.dataset.region === region)?.focus({ preventScroll: true })
  }

  unfocus(event) {
    event?.preventDefault?.()
    if (this.depth !== "region") return
    this.enter()
    this.opener?.focus?.({ preventScroll: true })
  }

  escape() {
    if (this.depth === "region") this.unfocus()
  }

  sync() {
    const inRegion = this.depth === "region"
    this.element.classList.toggle(this.constructor.OPEN, this.depth !== null)
    this.element.classList.toggle(this.constructor.REGION, inRegion)
    this.asideTargets.forEach((aside) => { aside.inert = inRegion })
    this.controlsTarget.hidden = this.depth !== "map"
    this.barTarget.hidden = this.depth === null
    this.panelTargets.forEach((panel) => { panel.hidden = !(inRegion && panel.dataset.region === this.region?.id) })
    // Controllers load lazily and can connect after these events fire, so they read the state from here.
    this.element.dataset.exploreDepth = this.depth ?? ""
    this.element.dataset.exploreRegion = this.region?.id ?? ""
    this.dispatch("depth", { detail: { region: this.region?.id ?? null } })
  }

  openJournal() {
    const book = this.asideTargets.find((aside) => aside.classList.contains("home-book"))
    this.application.getControllerForElementAndIdentifier(book, "book")?.open()
  }

  address(path) {
    const url = new URL(path, location.origin)
    if (url.href === location.href) return
    window.Turbo ? window.Turbo.navigator.history.push(url) : history.pushState({}, "", url)
  }

  // Turbo snapshots the page before caching it; a snapshot of a zoomed region would restore wrong.
  reset() {
    if (this.depth === null) return
    this.depth = "map"
    this.region = null
    this.sync()
  }
}
