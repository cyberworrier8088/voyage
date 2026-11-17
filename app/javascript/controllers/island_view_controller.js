import { Controller } from "@hotwired/stimulus"

const NARROW = "(max-width: 40rem)"

// The focused island as a walkable 3D scene over the map. The scene is built on the first focus
// and kept for the page; devices that can't run it, or run it slowly, keep the flat map and its walker.
// The camera follows the map's own zoom, so at rest the island sits exactly on the map art.
export default class extends Controller {
  static targets = ["canvas"]
  static values = { spec: String, height: String, sprites: String, regions: Object }

  connect() {
    this.depth()
  }

  disconnect() {
    clearTimeout(this.hiding)
    this.view?.destroy()
    this.view = null
    this.loading = null
    this.shown = null
    this.overview?.removeAttribute("data-island-view")
  }

  get overview() {
    return this.element.closest("[data-explore-depth]")
  }

  get map() {
    return this.overview?.querySelector("[data-map-zoom-target='map']")
  }

  depth() {
    const root = this.overview
    const id = root?.dataset.exploreDepth === "region" ? root.dataset.exploreRegion : null
    const region = id && this.regionsValue[id]
    if (region && !this.unavailable && !window.matchMedia(NARROW).matches) this.show(id, region)
    else this.hide()
  }

  async show(id, region) {
    this.wanted = id
    const view = await this.load(region)
    if (!view || this.wanted !== id) return
    clearTimeout(this.hiding)
    if (this.shown !== id) {
      const scale = this.spec.scale
      const xs = region.outline.map(([x]) => x), ys = region.outline.map(([, y]) => y)
      const centre = [(Math.min(...xs) + Math.max(...xs)) / 2 * scale, (Math.min(...ys) + Math.max(...ys)) / 2 * scale]
      view.setFocus(this.spec.regions.indexOf(region.slug))
      view.straighten()
      view.track(...centre, () => this.mapView())
      view.place(region.start[0] * scale, region.start[1] * scale)
      this.shown = id
    }
    this.live = true
    view.resume()
    this.toggle(true)
  }

  // The view keeps rendering through the fade and until it has turned back to the map's angle,
  // because the water under the map follows it until then.
  hide() {
    this.wanted = null
    const on = this.element.classList.contains("island-view--on")
    this.toggle(false)
    if (!this.view || !on) return this.view?.pause()
    this.view.straighten()
    const fade = performance.now() + this.fadeMs()
    clearTimeout(this.hiding)
    const finish = () => {
      if (performance.now() < fade || !this.view?.settled()) return (this.hiding = setTimeout(finish, 50))
      this.view.pause()
      this.release()
    }
    finish()
  }

  fadeMs() {
    return Math.max(...getComputedStyle(this.element).transitionDuration.split(",").map((d) => parseFloat(d) * (d.includes("ms") ? 1 : 1000)))
  }

  // Where map unit 0,0 falls on the canvas and CSS pixels per map unit, read from the map SVG's live box.
  mapView() {
    const svg = this.map
    if (!svg) return null
    const { x: vx, y: vy, width: vw, height: vh } = svg.viewBox.baseVal
    const box = svg.getBoundingClientRect()
    const canvas = this.canvasTarget.getBoundingClientRect()
    const s = Math.min(box.width / vw, box.height / vh)
    return {
      x: box.left - canvas.left + (box.width - vw * s) / 2 - vx * s,
      y: box.top - canvas.top + (box.height - vh * s) / 2 - vy * s,
      s
    }
  }

  release() {
    this.live = false
    this.dispatch("frame", { target: window, detail: { project: null } })
  }

  frame() {
    if (!this.live) return
    const box = this.canvasTarget.getBoundingClientRect()
    const scale = this.spec.scale
    const ground = this.view.ground()
    this.dispatch("frame", {
      target: window,
      detail: {
        project: (x, y) => {
          const p = this.view.project(x * scale, y * scale)
          return { x: box.left + p.x, y: box.top + p.y }
        },
        ground: { ...ground, e: ground.e + box.left, f: ground.f + box.top }
      }
    })
  }

  reset() {
    this.hide()
  }

  toggle(on) {
    if (this.element.classList.contains("island-view--on") === on) return
    this.element.classList.toggle("island-view--on", on)
    this.overview?.toggleAttribute("data-island-view", on)
    this.dispatch("toggle", { detail: { open: on } })
  }

  load(region) {
    this.loading ||= this.mount(region).catch((error) => {
      console.warn("island view unavailable, keeping the 2D map", error)
      this.unavailable = true
      return null
    })
    return this.loading
  }

  async mount(region) {
    const worker = import.meta.resolve("island_engine")
    const { mount, canRun } = await import("island_engine")
    if (!canRun()) {
      this.unavailable = true
      return null
    }
    this.spec = await (await fetch(this.specValue)).json()
    const scale = this.spec.scale
    const view = await mount(this.canvasTarget, {
      spec: this.spec, heightUrl: this.heightValue, spriteUrl: this.spritesValue, worker,
      region: this.spec.regions.indexOf(region.slug), start: [region.start[0] * scale, region.start[1] * scale],
      onSlow: () => this.fallback(),
      onFrame: () => this.frame()
    })
    if (!this.element.isConnected) {
      view.destroy()
      return null
    }
    view.pause()
    return (this.view = view)
  }

  fallback() {
    this.unavailable = true
    clearTimeout(this.hiding)
    this.toggle(false)
    this.view?.destroy()
    this.view = null
    this.release()
  }
}
