import { Controller } from "@hotwired/stimulus"

// The stops on a region's campaign trail. Clicking one asks the region panel to show that step.
export default class extends Controller {
  static targets = ["node", "path", "sprite"]
  static WALK_MS = 2000

  // The map controller connects and draws its first frame before this one, so catch
  // up from whatever viewBox it currently shows rather than assuming a default.
  connect() {
    const svg = this.element.closest(".map-stage__zoom")?.querySelector("svg[viewBox]")
    const viewBox = svg?.getAttribute("viewBox").split(" ").map(Number)
    if (viewBox?.length === 4 && !viewBox.some(isNaN)) this.reposition({ detail: { viewBox } })
  }

  disconnect() {
    clearTimeout(this.walkTimer)
  }

  // The frame event reaches every region's trail; only the one just revealed plays its walk cycle.
  walk() {
    if (!this.hasSpriteTarget || this.element.closest("[data-region]")?.hidden) return
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    clearTimeout(this.walkTimer)
    this.spriteTarget.classList.add("map-trail__sprite--walking")
    this.walkTimer = setTimeout(() => this.spriteTarget.classList.remove("map-trail__sprite--walking"), this.constructor.WALK_MS)
  }

  select(event) {
    const node = event.currentTarget
    this.nodeTargets.forEach((n) => n.setAttribute("aria-pressed", String(n === node)))
    this.dispatch("select", { detail: { region: this.region, index: node.dataset.trailIndex } })
  }

  clear() {
    this.nodeTargets.forEach((n) => n.setAttribute("aria-pressed", "false"))
  }

  get region() {
    return this.element.closest("[data-region]")?.dataset.region
  }

  reposition({ detail: { viewBox } }) {
    const [vx, vy, vw, vh] = viewBox
    const place = (element) => {
      const x = ((Number(element.dataset.mapX) - vx) / vw) * 100
      const y = ((Number(element.dataset.mapY) - vy) / vh) * 100
      element.style.left = `${x}%`
      element.style.top = `${y}%`
      return `${x},${y}`
    }
    const points = this.nodeTargets.map(place)
    if (this.hasSpriteTarget) place(this.spriteTarget)
    if (this.hasPathTarget) this.pathTarget.setAttribute("points", points.join(" "))
  }
}
