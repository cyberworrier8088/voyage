import { Controller } from "@hotwired/stimulus"

const NARROW = "(max-width: 40rem)"

// The focused island as a walkable 3D scene over the map. The scene is built on the first focus
// and kept for the page; devices that can't run it, or run it slowly, keep the flat map and its walker.
export default class extends Controller {
  static targets = ["canvas"]
  static values = { spec: String, height: String, sprites: String, regions: Object }

  connect() {
    this.depth()
  }

  disconnect() {
    this.view?.destroy()
    this.view = null
    this.loading = null
    this.shown = null
    this.overview?.removeAttribute("data-island-view")
  }

  get overview() {
    return this.element.closest("[data-explore-depth]")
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
    if (this.shown !== id) {
      const scale = this.spec.scale
      view.setFocus(this.spec.regions.indexOf(region.slug))
      view.frameRegion(region.outline.map(([x, y]) => [x * scale, y * scale]), this.placement(id))
      view.place(region.start[0] * scale, region.start[1] * scale)
      this.shown = id
    }
    view.resume()
    this.toggle(true)
  }

  hide() {
    this.wanted = null
    if (this.element.classList.contains("island-view--on")) this.dispatch("frame", { target: window, detail: { project: null } })
    this.toggle(false)
    this.view?.pause()
  }

  frame() {
    if (!this.shown) return
    const box = this.canvasTarget.getBoundingClientRect()
    const scale = this.spec.scale
    this.dispatch("frame", {
      target: window,
      detail: {
        project: (x, y) => {
          const p = this.view.project(x * scale, y * scale)
          return { x: box.left + p.x, y: box.top + p.y }
        }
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
    this.hide()
    this.view?.destroy()
    this.view = null
  }

  // The island centres in the open span beside the region panel, sized to that span.
  placement(id) {
    const card = document.querySelector(`.map-panel[data-region="${id}"] .map-panel__card`)
    const stage = this.element.getBoundingClientRect()
    const box = card?.getBoundingClientRect()
    if (!box?.width || box.top >= stage.bottom || box.bottom <= stage.top) return {}
    const left = Math.max(0, box.left - stage.left)
    const right = Math.max(0, stage.right - box.right)
    const [a, b] = left >= right ? [0, left] : [stage.width - right, stage.width]
    return { x: (a + b) / 2 / stage.width }
  }
}
