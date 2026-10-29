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
    const points = {}
    this.nodeTargets.forEach((node) => {
      const x = ((Number(node.dataset.mapX) - vx) / vw) * 100
      const y = ((Number(node.dataset.mapY) - vy) / vh) * 100
      node.style.left = `${x}%`
      node.style.top = `${y}%`
      points[node.dataset.trailIndex] = [x, y]
    })
    this.pathTargets.forEach((line) => {
      const from = points[line.dataset.from]
      const to = points[line.dataset.to]
      if (!from || !to) return
      line.setAttribute("x1", from[0])
      line.setAttribute("y1", from[1])
      line.setAttribute("x2", to[0])
      line.setAttribute("y2", to[1])
    })
  }
}
