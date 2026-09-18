import { Controller } from "@hotwired/stimulus"

const FULL = [0, 0, 1648, 814]

// One map for the cards, the map and any region. The view box stays on the full map while a
// zoom glides as a transform on this wrapper, then the region's frame is baked into the view box
// so the trail can be laid out against it; leaving reverses the same two steps.
export default class extends Controller {
  static targets = ["map", "trail", "art"]
  static values = { near: String, far: String }

  connect() {
    this.onResize = () => this.layoutTrail()
    window.addEventListener("resize", this.onResize)
    this.state ||= "cards"
  }

  // An outlet can be called before its own connect() has run, so the query is made on first use.
  get narrowQuery() {
    return (this.narrow ||= window.matchMedia("(max-width: 40rem)"))
  }

  disconnect() {
    window.removeEventListener("resize", this.onResize)
  }

  get instant() {
    return this.narrowQuery.matches || window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  map(animate = true) {
    this.unbake()
    this.glide(this.zoomTransform(1.08), animate)
    this.state = "map"
  }

  cards() {
    this.unbake()
    this.glide("none", true)
    this.state = "cards"
  }

  focus({ region, frame, narrow, animate = true }) {
    const box = this.parse(this.narrowQuery.matches && narrow ? narrow : frame)
    this.warm()
    this.unbake()
    this.region = region
    this.frame = box
    const finish = () => this.bake(box, region)
    if (!animate || this.instant) {
      this.element.style.transition = "none"
      this.element.style.transform = this.frameTransform(box)
      finish()
      return
    }
    this.glide(this.frameTransform(box), true, finish)
    this.state = "region"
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
    this.sharpen(true)
    this.dispatch("frame", { detail: { viewBox: box } })
  }

  // The map is a raster so every glide is a cheap composite; the finer raster only replaces it
  // once a region is baked in, never mid-animation.
  sharpen(close) {
    if (!this.hasArtTarget || !this.farValue) return
    const want = close && window.devicePixelRatio > 1 ? this.farValue : this.nearValue
    if (this.artTarget.getAttribute("href") !== want) this.artTarget.setAttribute("href", want)
  }

  warm() {
    if (this.farValue && !this.warmed) {
      this.warmed = true
      new Image().src = this.farValue
    }
  }

  unbake() {
    if (!this.baked) return
    this.sharpen(false)
    this.mapTarget.setAttribute("viewBox", FULL.join(" "))
    this.mapTarget.setAttribute("preserveAspectRatio", "xMidYMid slice")
    this.element.style.transition = "none"
    this.element.style.transform = this.frameTransform(this.frame)
    this.element.getBoundingClientRect()
    this.trailTargets.forEach((trail) => { trail.hidden = true })
    this.baked = false
  }

  // The trail box is the rectangle the frame paints into, so its percentage stops land on the map.
  layoutTrail() {
    if (!this.baked || !this.frame) return
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return
    const [x, y, w, h] = this.frame
    const stage = this.element.getBoundingClientRect()
    const a = new DOMPoint(x, y).matrixTransform(matrix)
    const b = new DOMPoint(x + w, y + h).matrixTransform(matrix)
    this.trailTargets.forEach((trail) => {
      trail.style.left = `${a.x - stage.left}px`
      trail.style.top = `${a.y - stage.top}px`
      trail.style.width = `${b.x - a.x}px`
      trail.style.height = `${b.y - a.y}px`
    })
  }

  // The full map is drawn to cover the stage; this transform shows the frame fitted inside it instead.
  frameTransform([x, y, w, h]) {
    const { width: W, height: H } = this.element.getBoundingClientRect()
    const k = Math.max(W / FULL[2], H / FULL[3])
    const ox = (W - FULL[2] * k) / 2
    const oy = (H - FULL[3] * k) / 2
    const s = Math.min(W / w, H / h) / k
    const tx = W / 2 - (ox + (x + w / 2) * k) * s
    const ty = H / 2 - (oy + (y + h / 2) * k) * s
    return `translate(${tx.toFixed(2)}px, ${ty.toFixed(2)}px) scale(${s.toFixed(5)})`
  }

  zoomTransform(s) {
    const { width: W, height: H } = this.element.getBoundingClientRect()
    return `translate(${(W * (1 - s) / 2).toFixed(2)}px, ${(H * (1 - s) / 2).toFixed(2)}px) scale(${s})`
  }

  parse(text) {
    const box = (text || "").split(" ").map(Number)
    return box.length === 4 && !box.some(isNaN) ? box : null
  }
}
