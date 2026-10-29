import { Controller } from "@hotwired/stimulus"

const CELL = 6
const SPEED = 110
const WIDTH = 44
const HEIGHT = 66
const FACINGS = ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]
const ART = {
  south: ["south", false], north: ["north", false], west: ["west", false], east: ["west", true],
  southwest: ["southwest", false], southeast: ["southwest", true],
  northwest: ["northwest", false], northeast: ["northwest", true]
}

// The voyager on one island. A click on open ground walks it there around the obstacle
// footprints; obstacles whose base is below its feet are redrawn over it so it passes behind them.
// On an island with a campaign it is pinned to the member's current step and doesn't walk.
export default class extends Controller {
  static targets = ["sprite", "occluder"]
  static values = {
    region: String, walkable: Array, obstacles: Array, art: Object, x: Number, y: Number, facing: String,
    pinned: Boolean
  }

  connect() {
    this.place(this.xValue, this.yValue)
    this.face(this.facingValue, false)
    this.depth()
  }

  disconnect() {
    this.stop()
  }

  get focused() {
    return this.element.closest("[data-explore-region]")?.dataset.exploreRegion === this.regionValue
  }

  depth() {
    const focused = this.focused
    this.spriteTarget.setAttribute("visibility", focused ? "visible" : "hidden")
    this.element.classList.toggle("map-walk--active", focused && !this.pinnedValue)
    if (!focused) this.stop()
    this.occlude()
  }

  go(event) {
    if (!this.focused || this.pinnedValue) return
    event.preventDefault()
    event.stopPropagation()
    const svg = this.element.ownerSVGElement
    const point = new DOMPoint(event.clientX, event.clientY).matrixTransform(svg.getScreenCTM().inverse())
    if (!this.passable(point.x, point.y)) return

    const path = this.route(point.x, point.y)
    if (!path) return
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      this.stop()
      this.place(point.x, point.y)
      this.face(this.heading(path.at(-2) ?? { x: this.x, y: this.y }, point), false)
      return
    }
    this.follow(path)
  }

  follow(path) {
    this.stop()
    this.path = path
    this.leg = 0
    this.last = performance.now()
    this.spriteTarget.classList.add("map-walk__sprite--walking")
    this.frame = requestAnimationFrame((now) => this.step(now))
  }

  step(now) {
    let budget = ((now - this.last) / 1000) * SPEED
    this.last = now
    while (budget > 0 && this.leg < this.path.length) {
      const target = this.path[this.leg]
      const dx = target.x - this.x
      const dy = target.y - this.y
      const distance = Math.hypot(dx, dy)
      if (distance <= budget) {
        this.place(target.x, target.y)
        budget -= distance
        this.leg += 1
      } else {
        this.face(this.heading({ x: this.x, y: this.y }, target), true)
        this.place(this.x + (dx / distance) * budget, this.y + (dy / distance) * budget)
        budget = 0
      }
    }
    if (this.leg < this.path.length) {
      this.frame = requestAnimationFrame((next) => this.step(next))
    } else {
      this.stop()
    }
  }

  stop() {
    cancelAnimationFrame(this.frame)
    this.frame = null
    this.path = null
    this.spriteTarget.classList.remove("map-walk__sprite--walking")
    this.face(this.facing, false)
  }

  place(x, y) {
    this.x = x
    this.y = y
    const sprite = this.spriteTarget
    sprite.setAttribute("x", (x - WIDTH / 2).toFixed(2))
    sprite.setAttribute("y", (y - HEIGHT).toFixed(2))
    sprite.setAttribute("transform", this.mirrored ? `translate(${(2 * x).toFixed(2)} 0) scale(-1 1)` : "")
    this.element.dataset.walkX = x.toFixed(1)
    this.element.dataset.walkY = y.toFixed(1)
    this.occlude()
  }

  face(facing, walking) {
    const [art, mirrored] = ART[facing] ?? ART.south
    this.facing = facing
    this.mirrored = mirrored
    this.spriteTarget.setAttribute("href", this.artValue[art][walking ? "walk" : "still"])
    this.spriteTarget.setAttribute("transform", mirrored ? `translate(${(2 * this.x).toFixed(2)} 0) scale(-1 1)` : "")
    this.element.dataset.walkFacing = facing
  }

  heading(from, to) {
    const angle = Math.atan2(to.y - from.y, to.x - from.x)
    return FACINGS[((Math.round(angle / (Math.PI / 4)) % 8) + 8) % 8]
  }

  occlude() {
    this.occluderTargets.forEach((image) => {
      const behind = this.focused && this.y < Number(image.dataset.base)
      image.setAttribute("visibility", behind ? "visible" : "hidden")
    })
  }

  passable(x, y) {
    return inside(this.walkableValue, x, y) && !this.obstaclesValue.some((footprint) => inside(footprint, x, y))
  }

  // Cells on a coarse grid over the ground, searched with A* and then pulled straight where
  // the line of sight is clear, so a walk looks like a direct stroll rather than a staircase.
  get grid() {
    if (this.cells) return this.cells
    const xs = this.walkableValue.map((p) => p[0])
    const ys = this.walkableValue.map((p) => p[1])
    const minX = Math.min(...xs)
    const minY = Math.min(...ys)
    const cols = Math.ceil((Math.max(...xs) - minX) / CELL) + 1
    const rows = Math.ceil((Math.max(...ys) - minY) / CELL) + 1
    const open = new Uint8Array(cols * rows)
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        open[r * cols + c] = this.passable(minX + c * CELL, minY + r * CELL) ? 1 : 0
      }
    }
    return (this.cells = { minX, minY, cols, rows, open })
  }

  // Campaign steps sit on the island outline rather than its ground, so a start can be well
  // off the grid; the nearest open cell is the way back on.
  cellAt(x, y) {
    const { minX, minY, cols, rows, open } = this.grid
    const c0 = Math.round((x - minX) / CELL)
    const r0 = Math.round((y - minY) / CELL)
    if (c0 >= 0 && r0 >= 0 && c0 < cols && r0 < rows && open[r0 * cols + c0]) return [c0, r0]
    let best = null
    let bestDistance = Infinity
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        if (!open[r * cols + c]) continue
        const distance = Math.hypot(c - c0, r - r0)
        if (distance < bestDistance) [best, bestDistance] = [[c, r], distance]
      }
    }
    return best
  }

  route(x, y) {
    const { minX, minY } = this.grid
    const goal = this.cellAt(x, y)
    if (!goal) return null
    let cells = this.search(this.cellAt(this.x, this.y), goal)
    if (!cells) {
      // The start sits in a pocket of ground the goal can't reach, so step onto the nearest cell that can.
      const reachable = this.search(goal, null)
      const [c0, r0] = [Math.round((this.x - minX) / CELL), Math.round((this.y - minY) / CELL)]
      const start = reachable.reduce((best, cell) =>
        Math.hypot(cell[0] - c0, cell[1] - r0) < Math.hypot(best[0] - c0, best[1] - r0) ? cell : best)
      cells = this.search(start, goal)
    }
    if (!cells) return null
    const points = cells.map(([c, r]) => ({ x: minX + c * CELL, y: minY + r * CELL }))
    points.push({ x, y })
    return this.straighten([{ x: this.x, y: this.y }, ...points]).slice(1)
  }

  // A* from start to goal, returning the cells in order; with no goal, every cell reachable from start.
  search(start, goal) {
    const { cols, rows, open } = this.grid
    const key = ([c, r]) => r * cols + c
    const h = ([c, r]) => (goal ? Math.hypot(c - goal[0], r - goal[1]) : 0)
    const g = new Map([[key(start), 0]])
    const from = new Map()
    const queue = [[h(start), start]]
    const seen = new Set()
    const visited = []
    while (queue.length) {
      if (goal) queue.sort((a, b) => a[0] - b[0])
      const [, cell] = queue.shift()
      const id = key(cell)
      if (seen.has(id)) continue
      seen.add(id)
      visited.push(cell)
      if (goal && id === key(goal)) {
        const cells = []
        for (let step = cell; step; step = from.get(key(step))) cells.unshift(step)
        return cells
      }
      for (const dc of [-1, 0, 1]) {
        for (const dr of [-1, 0, 1]) {
          if (!dc && !dr) continue
          const c = cell[0] + dc
          const r = cell[1] + dr
          if (c < 0 || r < 0 || c >= cols || r >= rows || !open[r * cols + c]) continue
          if (dc && dr && (!open[cell[1] * cols + c] || !open[r * cols + cell[0]])) continue
          const cost = g.get(id) + Math.hypot(dc, dr)
          const next = [c, r]
          if (cost < (g.get(key(next)) ?? Infinity)) {
            g.set(key(next), cost)
            from.set(key(next), cell)
            queue.push([cost + h(next), next])
          }
        }
      }
    }
    return goal ? null : visited
  }

  straighten(points) {
    const kept = [points[0]]
    let anchor = 0
    for (let i = 2; i <= points.length; i++) {
      if (i === points.length || !this.clear(points[anchor], points[i])) {
        kept.push(points[i - 1])
        anchor = i - 1
      }
    }
    return kept
  }

  clear(a, b) {
    const steps = Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / (CELL / 2))
    for (let i = 1; i < steps; i++) {
      const t = i / steps
      if (!this.passable(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)) return false
    }
    return true
  }
}

function inside(polygon, x, y) {
  let hit = false
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [xi, yi] = polygon[i]
    const [xj, yj] = polygon[j]
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) hit = !hit
  }
  return hit
}
