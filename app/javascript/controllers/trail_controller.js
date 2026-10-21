import { Controller } from "@hotwired/stimulus"

// The stops on a region's campaign trail. Clicking one asks the region panel to show that step.
export default class extends Controller {
  static targets = ["node", "path"]

  // The map controller connects and draws its first frame before this one, so catch
  // up from whatever viewBox it currently shows rather than assuming a default.
  connect() {
    const svg = this.element.closest(".map-stage__zoom")?.querySelector("svg[viewBox]")
    const viewBox = svg?.getAttribute("viewBox").split(" ").map(Number)
    if (viewBox?.length === 4 && !viewBox.some(isNaN)) this.reposition({ detail: { viewBox } })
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
    if (this.hasPathTarget) this.pathTarget.setAttribute("points", points.join(" "))
  }
}
