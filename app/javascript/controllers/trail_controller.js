import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["node", "popover", "path"]

  // The map controller connects and draws its first frame before this one, so catch
  // up from whatever viewBox it currently shows rather than assuming a default.
  connect() {
    const svg = this.element.closest(".map-stage__zoom")?.querySelector("svg[viewBox]")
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
      this.place(popover, event.currentTarget)
    }
  }

  static SIDES = ["right", "left", "below", "above"]

  // Tries each side of the stop and keeps the first that stays on the map and covers no other stop,
  // otherwise the one covering fewest.
  place(popover, node) {
    if (window.matchMedia("(max-width: 40rem)").matches) return
    const stage = this.element.getBoundingClientRect()
    const others = this.nodeTargets.filter((n) => n !== node).map((n) => n.getBoundingClientRect())
    let best = { side: this.constructor.SIDES[0], score: Infinity }
    for (const side of this.constructor.SIDES) {
      this.side(popover, side)
      const box = popover.getBoundingClientRect()
      const outside = box.left < stage.left - 4 || box.right > stage.right + 4 || box.top < stage.top - 4 || box.bottom > stage.bottom + 4
      const covered = others.filter((o) => !(o.right < box.left || o.left > box.right || o.bottom < box.top || o.top > box.bottom)).length
      const score = covered + (outside ? 100 : 0)
      if (score === 0) return
      if (score < best.score) best = { side, score }
    }
    this.side(popover, best.side)
  }

  side(popover, side) {
    this.constructor.SIDES.forEach((s) => popover.classList.toggle(`map-trail__popover--${s}`, s === side))
  }

  // Escape with a stop open closes only the stop; the page-level Escape must not also zoom out.
  closeAll(event) {
    const open = this.popoverTargets.some((p) => !p.hidden)
    this.popoverTargets.forEach((p) => (p.hidden = true))
    this.nodeTargets.forEach((n) => n.setAttribute("aria-expanded", "false"))
    if (open && event?.type === "keydown") event.stopPropagation()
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
