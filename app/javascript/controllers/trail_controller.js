import { Controller } from "@hotwired/stimulus"

// Trail node popovers on the region map: one open at a time, closed by a
// second click on the node, a click elsewhere, Escape, or the Close button.
// Nodes carry map coordinates; `reposition` moves them to match whatever
// viewBox map_zoom_controller.js has just drawn.
export default class extends Controller {
  static targets = ["node", "popover", "path"]

  // The map controller connects (and draws its first frame) before this one,
  // so catch up from whatever viewBox the map currently shows.
  connect() {
    const svg = this.element.parentElement.querySelector("svg[viewBox]")
    const viewBox = svg?.getAttribute("viewBox").split(" ").map(Number)
    if (viewBox?.length === 4 && !viewBox.some(isNaN)) this.reposition({ detail: { viewBox } })
  }

  toggle(event) {
    const index = event.currentTarget.dataset.trailIndex
    const popover = this.popoverTargets.find((p) => p.dataset.trailIndex === index)
    const open = popover.hidden

    this.closeAll()
    if (open) {
      popover.hidden = false
      event.currentTarget.setAttribute("aria-expanded", "true")
    }
  }

  closeAll() {
    this.popoverTargets.forEach((p) => (p.hidden = true))
    this.nodeTargets.forEach((n) => n.setAttribute("aria-expanded", "false"))
  }

  closeOutside(event) {
    if (!this.element.contains(event.target)) this.closeAll()
  }

  reposition({ detail: { viewBox } }) {
    const [vx, vy, vw, vh] = viewBox
    const percent = (el) => [
      ((Number(el.dataset.mapX) - vx) / vw) * 100,
      ((Number(el.dataset.mapY) - vy) / vh) * 100
    ]

    const points = this.nodeTargets.map((node) => {
      const [x, y] = percent(node)
      node.style.left = `${x}%`
      node.style.top = `${y}%`
      return `${x},${y}`
    })
    if (this.hasPathTarget) this.pathTarget.setAttribute("points", points.join(" "))

    this.popoverTargets.forEach((popover) => {
      const [x, y] = percent(popover)
      popover.style.left = `${x}%`
      popover.style.top = `${y}%`
      popover.classList.toggle("map-trail__popover--left", x > 55)
      popover.classList.toggle("map-trail__popover--right", x <= 55)
    })
  }
}
