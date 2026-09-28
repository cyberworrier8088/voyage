import { Controller } from "@hotwired/stimulus"

const EDGE = 8
const clamp = (value, size, extent) => Math.max(EDGE, Math.min(value, extent - size - EDGE))

export default class extends Controller {
  static targets = ["ring", "card", "title", "body", "count", "back", "next", "skip", "hint"]
  static values = { steps: Array, seenUrl: String, boardUrl: String, seenOnOpen: Boolean }

  static PAD = 8
  static GAP = 32

  connect() {
    this.steps = this.resolve()

    if (this.steps.length === 0) return this.finish()

    this.index = 0
    // Tracks which step `draw` last wrote text for, so scroll/resize redraws don't re-announce the same step and steal focus.
    this.said = null
    this.watcher = new ResizeObserver(this.schedule)
    this.watcher.observe(document.documentElement)
    this.element.hidden = false
    this.draw()

    addEventListener("resize", this.schedule)
    addEventListener("scroll", this.schedule, { capture: true, passive: true })
    document.addEventListener("keydown", this.onKeydown)
    document.addEventListener("input", this.syncNext)
    document.addEventListener("tour:changed", this.rebuild)

    // Marks the tour seen as soon as it's shown, not only on finish, so leaving mid-tour doesn't show it again.
    if (this.seenOnOpenValue) this.markSeen()
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    document.documentElement.classList.remove("tour-locked")
    this.watcher?.disconnect()
    removeEventListener("resize", this.schedule)
    removeEventListener("scroll", this.schedule, { capture: true })
    document.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("input", this.syncNext)
    document.removeEventListener("tour:changed", this.rebuild)
  }

  resolve() {
    return this.stepsValue
      .map((step) => ({ ...step, node: step.target ? document.querySelector(step.target) : null }))
      .filter((step) => step.node || !step.target)
  }

  rebuild = () => {
    const here = this.steps[this.index]?.target

    this.steps = this.resolve()
    if (this.steps.length === 0) return this.finish()

    const found = this.steps.findIndex((step) => step.target === here)
    this.index = found >= 0 ? found : Math.min(this.index, this.steps.length - 1)
    this.said = null
    this.draw()
  }

  next() {
    if (this.blocked) return
    if (this.index + 1 < this.steps.length) this.move(1)
    else this.finish()
  }

  back() {
    if (this.index > 0) this.move(-1)
  }

  move(by) {
    this.index += by
    this.draw()
  }

  onKeydown = (event) => {
    if (event.key === "Escape" && !this.held) this.finish()
  }

  get held() {
    return Boolean(this.steps[this.index]?.hold)
  }

  get required() {
    return (this.steps[this.index]?.require || [])
      .map((selector) => document.querySelector(selector))
      .filter(Boolean)
  }

  get blocked() {
    return this.required.some((field) => field.value.trim() === "")
  }

  get open() {
    return this.held || this.required.length > 0 || Boolean(this.steps[this.index]?.open)
  }

  syncNext = () => {
    const blocked = this.blocked

    this.nextTarget.disabled = blocked
    this.hintTarget.hidden = !blocked
  }

  schedule = () => {
    if (this.frame) return

    this.frame = requestAnimationFrame(() => {
      this.frame = null
      this.draw()
    })
  }

  draw = () => {
    const step = this.steps[this.index]
    const { PAD } = this.constructor
    const arrived = this.said !== this.index

    if (arrived && this.offscreen(step.node)) step.node.scrollIntoView({ block: "nearest", inline: "nearest" })
    const box = step.node?.isConnected ? step.node.getBoundingClientRect() : null
    if (arrived) this.watch(step.node)

    this.ringTarget.hidden = !box
    this.element.classList.toggle("tour--whole", !box)
    if (box) this.ring(box)

    this.say(step)
    this.backTarget.hidden = this.index === 0
    this.nextTarget.textContent = this.index + 1 === this.steps.length ? "Done" : "Next"
    this.nextTarget.hidden = this.held
    this.skipTarget.hidden = this.held
    this.element.classList.toggle("tour--open", this.open)
    this.syncNext()

    const clean = this.place(step.place, box, this.avoid(step, box))

    if (!clean && this.fits(box)) {
      scrollBy({ top: box.top - PAD - EDGE, behavior: "instant" })
      const moved = step.node.getBoundingClientRect()
      this.ring(moved)
      this.place(step.place, moved, this.avoid(step, moved))
    }

    this.pin(box)
  }

  ring(box) {
    const { PAD } = this.constructor
    const node = this.steps[this.index].node
    const shaped = [ node, node.firstElementChild ].find((el) => el && parseFloat(getComputedStyle(el).borderRadius) > 0)
    const radius = shaped ? parseFloat(getComputedStyle(shaped).borderRadius) : 0

    Object.assign(this.ringTarget.style, {
      top: `${box.top - PAD}px`,
      left: `${box.left - PAD}px`,
      width: `${box.width + PAD * 2}px`,
      height: `${box.height + PAD * 2}px`,
      borderRadius: radius ? `${Math.min(radius + PAD, 999)}px` : ""
    })
  }

  pin(box) {
    document.documentElement.classList.toggle("tour-locked", this.fits(box))
  }

  fits(box) {
    const { PAD } = this.constructor

    return !box || box.height + PAD * 2 <= this.floor
  }

  say(step) {
    if (this.said === this.index) return
    this.said = this.index

    this.titleTarget.textContent = step.title
    this.bodyTarget.textContent = step.body
    this.countTarget.textContent = `${this.index + 1} of ${this.steps.length}`
    this.hintTarget.textContent = step.hint || ""

    // The card sits after the page in tab order, so a step that asks for typing focuses its first empty field instead.
    const empty = this.required.find((field) => field.value.trim() === "")
    if (empty) empty.focus({ preventScroll: true })
    else if (!this.held) this.cardTarget.focus({ preventScroll: true })
  }

  watch(node) {
    if (this.watched) this.watcher.unobserve(this.watched)
    this.watched = node?.isConnected ? node : null
    if (this.watched) this.watcher.observe(this.watched)
  }

  get floor() {
    const bar = document.querySelector(".sidebar__stack")?.getBoundingClientRect()
    return bar && bar.bottom >= innerHeight - 1 && bar.top > innerHeight / 2 ? bar.top : innerHeight
  }

  offscreen(node) {
    if (!node?.isConnected) return false

    const box = node.getBoundingClientRect()
    return box.top < 0 || box.bottom > this.floor
  }

  avoid(step, box) {
    const { GAP } = this.constructor
    const nodes = (step.require || []).map((selector) => document.querySelector(selector)).filter(Boolean)
    const groups = nodes.map((node) => node.parentElement?.querySelector("label") ? node.parentElement : node)
    const boxes = groups.length ? groups.map((node) => node.getBoundingClientRect()) : (box ? [ box ] : [])

    return boxes.map((b) => ({ top: b.top - GAP, left: b.left - GAP, bottom: b.bottom + GAP, right: b.right + GAP }))
  }

  place(side, box, avoid) {
    const { GAP } = this.constructor
    const card = this.cardTarget.getBoundingClientRect()
    const set = (at) => {
      this.cardTarget.style.top = `${at.top}px`
      this.cardTarget.style.left = `${at.left}px`
    }

    if (!box) {
      set({ top: (this.floor - card.height) / 2, left: (innerWidth - card.width) / 2 })
      return true
    }

    const positions = {
      right: () => ({ top: box.top, left: box.right + GAP }),
      left: () => ({ top: box.top, left: box.left - card.width - GAP }),
      top: () => ({ top: box.top - card.height - GAP, left: box.left }),
      bottom: () => ({ top: box.bottom + GAP, left: box.left })
    }
    const opposite = { right: "left", left: "right", top: "bottom", bottom: "top" }
    const order = [ ...new Set([ side, opposite[side], "bottom", "right", "left", "top" ].filter((s) => positions[s])) ]

    const overlap = (at) => avoid.reduce((sum, b) => {
      const height = Math.min(at.top + card.height, b.bottom) - Math.max(at.top, b.top)
      const width = Math.min(at.left + card.width, b.right) - Math.max(at.left, b.left)
      return sum + Math.max(0, height) * Math.max(0, width)
    }, 0)

    let best = null

    for (const where of order) {
      const raw = positions[where]()
      const at = { top: clamp(raw.top, card.height, this.floor), left: clamp(raw.left, card.width, innerWidth) }
      const area = overlap(at)

      if (area === 0) {
        set(at)
        return true
      }
      if (!best || area < best.area) best = { ...at, area }
    }

    set(best)
    return false
  }

  // The overlay closes regardless of whether markSeen succeeds, so a failed request can't lock the screen.
  finish() {
    document.documentElement.classList.remove("tour-locked")
    this.element.remove()
    this.markSeen().then(() => this.redrawBoard())
  }

  // POST, not GET, so a link prefetch can't mark the tour seen.
  markSeen() {
    return fetch(this.seenUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      credentials: "same-origin"
    }).catch(() => {})
  }

  redrawBoard() {
    const frame = document.getElementById("quest_board")
    if (!frame || !this.hasBoardUrlValue) return

    frame.classList.add("is-paying")
    frame.addEventListener("turbo:frame-load", () => {
      const travel = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--dur-travel")) || 0
      setTimeout(() => frame.classList.remove("is-paying"), travel + 50)
    }, { once: true })
    frame.src = this.boardUrlValue
  }
}
