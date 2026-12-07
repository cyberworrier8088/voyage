import { Controller } from "@hotwired/stimulus"

const FULL = [0, 0, 1600, 1200]

// One map for the whole map and any region. The view box stays on the full map while a
// zoom glides as a transform on this wrapper, then the region's frame is baked into the view box
// so the trail can be laid out against it; leaving reverses the same two steps.
export default class extends Controller {
  static targets = ["map", "trail"]

  connect() {
    this.resizeObserver = new ResizeObserver(() => this.refit())
    this.resizeObserver.observe(this.element)
    this.state ||= "map"
  }

  // An outlet can be called before its own connect() has run, so the query is made on first use.
  get narrowQuery() {
    return (this.narrow ||= window.matchMedia("(max-width: 40rem)"))
  }

  // Below this width the region panel stacks under the map instead of sitting beside it.
  get stackedQuery() {
    return (this.stacked ||= window.matchMedia("(width < 64rem)"))
  }

  disconnect() {
    this.resizeObserver.disconnect()
  }

  get instant() {
    return this.narrowQuery.matches || window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  map(animate = true) {
    this.unbake()
    this.glide(this.zoomTransform(1, 0.03), animate)
    this.state = "map"
  }

  focus({ region, frame, narrow, bounds, animate = true }) {
    this.request = { region, frame, narrow, bounds }
    const box = this.frameFor(this.request)
    this.unbake()
    this.region = region
    this.frame = box
    this.state = "region"
    const finish = () => this.bake(this.frame, region)
    if (!animate || this.instant) {
      this.element.style.transition = "none"
      this.element.style.transform = this.frameTransform(box)
      finish()
      return
    }
    this.glide(this.frameTransform(box), true, finish)
  }

  frameFor({ region, frame, narrow, bounds }) {
    if (this.stackedQuery.matches) return this.parse(narrow || frame)
    const panel = document.querySelector(`.map-panel[data-map-fit][data-region="${region}"]`)
    return (panel && this.fit(this.trailBounds(region) || bounds, this.parse(frame), panel)) || this.parse(frame)
  }

  // A campaign's stops, with room for their labels, so the island can run under the panel.
  trailBounds(region) {
    const nodes = [...document.querySelectorAll(`.map-trail-frame[data-region="${region}"] .map-trail__node`)]
    if (nodes.length < 2) return null
    const xs = nodes.map((n) => Number(n.dataset.mapX)), ys = nodes.map((n) => Number(n.dataset.mapY))
    const pad = 40
    return [Math.min(...xs) - pad, Math.min(...ys) - pad * 2, Math.max(...xs) + pad, Math.max(...ys) + pad]
  }

  // Fits the region into the part of the stage the panel, top bar and dock leave free, never closer than the server's frame.
  fit(bounds, frame, panel) {
    if (!bounds || !frame) return null
    const stage = this.element.getBoundingClientRect()
    const card = panel.getBoundingClientRect()
    if (!card.width || !stage.width) return null
    const gap = 24
    const onRight = card.left + card.width / 2 > stage.left + stage.width / 2
    const left = onRight ? stage.left + gap : card.right + gap
    const right = onRight ? card.left - gap : stage.right - gap
    const band = document.querySelector(".band")?.getBoundingClientRect()
    const dock = document.querySelector(".dock")?.getBoundingClientRect()
    const top = Math.min(card.top, band?.height ? band.bottom + gap : card.top) - stage.top
    const bottom = Math.max(card.bottom, dock?.height ? dock.top - gap : card.bottom) - stage.top
    const freeW = right - left, freeH = bottom - top
    if (freeW <= 0 || freeH <= 0) return null
    const [minX, minY, maxX, maxY] = bounds
    const W = stage.width, H = stage.height
    const s = Math.min(freeW * 0.9 / (maxX - minX), freeH * 0.9 / (maxY - minY), Math.min(W / frame[2], H / frame[3]))
    const w = W / s, h = H / s
    let x = (minX + maxX) / 2 - (left - stage.left + freeW / 2) / s
    let y = (minY + maxY) / 2 - (top + freeH / 2) / s
    // The view stays on the map only while that keeps the bounds in the free space.
    const onMap = Math.min(Math.max(x, 0), FULL[2] - w)
    const clear = (minX - onMap) * s >= left - stage.left && (maxX - onMap) * s <= right - stage.left
    if (w <= FULL[2] && clear) x = onMap
    y = Math.min(Math.max(y, -top / s), FULL[3] - h + (H - bottom) / s)
    return [x, y, w, h].map((n) => Math.round(n * 100) / 100)
  }

  refit() {
    if (this.baked && this.request && this.state === "region") {
      const box = this.frameFor(this.request)
      if (box && box.join(" ") !== this.frame?.join(" ")) {
        this.frame = box
        return this.bake(box, this.region)
      }
    }
    this.layoutTrail()
  }

  glide(transform, animate, then) {
    const wrap = this.element
    const id = (this.glideId = (this.glideId || 0) + 1)
    wrap.style.transformOrigin = "0 0"
    if (!animate || this.instant) {
      wrap.style.transition = "none"
      wrap.style.transform = transform
      then?.()
      return
    }
    wrap.style.transition = "transform var(--dur-travel) var(--ease-key)"
    wrap.style.transform = transform
    const done = (event) => {
      if (event.target !== wrap) return
      wrap.removeEventListener("transitionend", done)
      if (id === this.glideId) then?.()
    }
    wrap.addEventListener("transitionend", done)
  }

  // Once the glide lands, the same picture is drawn the plain way: the frame as the view box.
  bake(box, region) {
    const wrap = this.element
    wrap.style.transition = "none"
    wrap.style.transform = "none"
    this.mapTarget.setAttribute("viewBox", box.join(" "))
    this.mapTarget.setAttribute("preserveAspectRatio", "xMidYMid meet")
    this.baked = true
    this.trailTargets.forEach((trail) => { trail.hidden = this.region == null || trail.dataset.region !== String(region) })
    this.layoutTrail()
    this.dispatch("frame", { detail: { viewBox: box } })
  }

  unbake() {
    if (!this.baked) return
    this.mapTarget.setAttribute("viewBox", FULL.join(" "))
    this.mapTarget.setAttribute("preserveAspectRatio", "xMidYMid meet")
    this.element.style.transition = "none"
    this.element.style.transform = this.frameTransform(this.frame)
    this.element.getBoundingClientRect()
    this.trailTargets.forEach((trail) => { trail.hidden = true })
    this.baked = false
  }

  // Each trail's stops are percentages of the box the server laid it out in, so the trail covers that box on screen.
  layoutTrail() {
    if (!this.baked || !this.frame) return
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return
    const stage = this.element.getBoundingClientRect()
    this.trailTargets.forEach((trail) => {
      const [x, y, w, h] = this.parse(trail.dataset.viewBox) || this.frame
      const a = new DOMPoint(x, y).matrixTransform(matrix)
      const b = new DOMPoint(x + w, y + h).matrixTransform(matrix)
      trail.style.left = `${a.x - stage.left}px`
      trail.style.top = `${a.y - stage.top}px`
      trail.style.width = `${b.x - a.x}px`
      trail.style.height = `${b.y - a.y}px`
    })
  }

  // The full map is fitted inside the stage; this transform shows the frame fitted there instead.
  frameTransform([x, y, w, h]) {
    const { offsetWidth: W, offsetHeight: H } = this.element
    const k = Math.min(W / FULL[2], H / FULL[3])
    const ox = (W - FULL[2] * k) / 2
    const oy = (H - FULL[3] * k) / 2
    const s = Math.min(W / w, H / h) / k
    const tx = W / 2 - (ox + (x + w / 2) * k) * s
    const ty = H / 2 - (oy + (y + h / 2) * k) * s
    return `translate(${tx.toFixed(2)}px, ${ty.toFixed(2)}px) scale(${s.toFixed(5)})`
  }

  zoomTransform(s, shiftX) {
    const { offsetWidth: W, offsetHeight: H } = this.element
    return `translate(${(W * ((1 - s) / 2 + shiftX)).toFixed(2)}px, ${(H * (1 - s) / 2).toFixed(2)}px) scale(${s})`
  }

  parse(text) {
    const box = (text || "").split(" ").map(Number)
    return box.length === 4 && !box.some(isNaN) ? box : null
  }
}
