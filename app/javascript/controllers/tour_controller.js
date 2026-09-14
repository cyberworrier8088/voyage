import { Controller } from "@hotwired/stimulus"

// How close to the edge of the window the card is allowed to sit.
const EDGE = 8
const clamp = (value, size, extent) => Math.max(EDGE, Math.min(value, extent - size - EDGE))

// Onboarding walkthrough overlay. The dark half is one box-shadow on the
// ring (not 4 rects around a hole), so only the ring needs measuring/moving.
export default class extends Controller {
  static targets = ["ring", "card", "title", "body", "count", "back", "next", "skip", "hint"]
  static values = { steps: Array, seenUrl: String, boardUrl: String, seenOnOpen: Boolean }

  // Room between the ring and the thing it rings, and between the card and
  // everything else.
  static PAD = 8
  static GAP = 14

  connect() {
    this.steps = this.resolve()

    if (this.steps.length === 0) return this.finish()

    this.index = 0
    // Tracks which step `draw` last wrote text for, so scroll/resize redraws
    // don't re-announce the same step and steal focus every frame.
    this.said = null
    // Late layout shifts (fonts, images, frames) move the target without a
    // scroll or resize, so the page and the current target are watched too.
    this.watcher = new ResizeObserver(this.schedule)
    this.watcher.observe(document.documentElement)
    this.element.hidden = false
    this.draw()

    // Coalesced onto a frame: `draw` does read-write-read (measure, style,
    // measure again), a forced reflow per call, so it must run at most once
    // per frame rather than once per scroll/resize event.
    addEventListener("resize", this.schedule)
    addEventListener("scroll", this.schedule, { capture: true, passive: true })
    document.addEventListener("keydown", this.onKeydown)
    // Bound on the page, not per field, so `input` bubbling covers whichever
    // fields the current step requires without rewiring listeners per step.
    document.addEventListener("input", this.syncNext)
    // Fired when the page changes what the tour is pointing at (e.g. after
    // connecting Hackatime), so the step list can be recomputed.
    document.addEventListener("tour:changed", this.rebuild)

    // Marks the tour seen as soon as it's shown, not only on `finish`, so
    // leaving mid-tour doesn't show it again next visit.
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

  // A step with no target renders centered (the intro step). A step with a
  // target that can't be found on the page is dropped, not shown broken.
  resolve() {
    return this.stepsValue
      .map((step) => ({ ...step, node: step.target ? document.querySelector(step.target) : null }))
      .filter((step) => step.node || !step.target)
  }

  // Recomputes steps and finds the current step by target selector, not
  // index, since rebuilding is triggered by indexes having shifted.
  rebuild = () => {
    const here = this.steps[this.index]?.target

    this.steps = this.resolve()
    if (this.steps.length === 0) return this.finish()

    const found = this.steps.findIndex((step) => step.target === here)
    this.index = found >= 0 ? found : Math.min(this.index, this.steps.length - 1)
    // Force a redraw even if the index is unchanged: the step at that index
    // may now be a different one.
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

  // "held" steps require pressing the pointed-at element to advance; the
  // shade stops swallowing clicks and Skip/Next/Escape are disabled for it.
  get held() {
    return Boolean(this.steps[this.index]?.hold)
  }

  // Rule is "not empty", not "valid" — the form itself validates content.
  get required() {
    return (this.steps[this.index]?.require || [])
      .map((selector) => document.querySelector(selector))
      .filter(Boolean)
  }

  get blocked() {
    return this.required.some((field) => field.value.trim() === "")
  }

  // held/required steps need the page underneath interactive; `open: true`
  // covers a third case, a target that must stay scrollable/clickable under
  // the shade (the shade also swallows wheel events, not just clicks).
  get open() {
    return this.held || this.required.length > 0 || Boolean(this.steps[this.index]?.open)
  }

  syncNext = () => {
    const blocked = this.blocked

    this.nextTarget.disabled = blocked
    this.hintTarget.hidden = !blocked
  }

  // --- Drawing -----------------------------------------------------------

  // Coalesces scroll/resize into one redraw per frame. Step changes call
  // `draw` directly instead, so they land immediately, not a frame late.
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

    // Scrolled into view only when the step changes; a scroll redraw must
    // follow the target, not drag it back.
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

    // Nothing clears the target where the page sits: move the target to the
    // top of the window to make room underneath, then place again.
    if (!clean && arrived && this.fits(box)) {
      scrollBy({ top: box.top - PAD - EDGE, behavior: "instant" })
      const moved = step.node.getBoundingClientRect()
      this.ring(moved)
      this.place(step.place, moved, this.avoid(step, moved))
    }

    this.pin(box)
  }

  ring(box) {
    const { PAD } = this.constructor

    Object.assign(this.ringTarget.style, {
      top: `${box.top - PAD}px`,
      left: `${box.left - PAD}px`,
      width: `${box.width + PAD * 2}px`,
      height: `${box.height + PAD * 2}px`
    })
  }

  // The window stays put while a step is up, so scrolling can't skip past
  // it; a target taller than the window keeps scrolling so it can be read.
  pin(box) {
    document.documentElement.classList.toggle("tour-locked", this.fits(box))
  }

  fits(box) {
    const { PAD } = this.constructor

    return !box || box.height + PAD * 2 <= innerHeight
  }

  // Writes step text once per step change and focuses the card (a named
  // dialog), except for held steps, where focus must stay on the page target.
  say(step) {
    if (this.said === this.index) return
    this.said = this.index

    this.titleTarget.textContent = step.title
    this.bodyTarget.textContent = step.body
    this.countTarget.textContent = `${this.index + 1} of ${this.steps.length}`
    this.hintTarget.textContent = step.hint || ""

    if (!this.held) this.cardTarget.focus({ preventScroll: true })
  }

  watch(node) {
    if (this.watched) this.watcher.unobserve(this.watched)
    this.watched = node?.isConnected ? node : null
    if (this.watched) this.watcher.observe(this.watched)
  }

  offscreen(node) {
    if (!node?.isConnected) return false

    const box = node.getBoundingClientRect()
    return box.top < 0 || box.bottom > innerHeight
  }

  // What the card must not sit on: the fields a step asks for when it has
  // them, otherwise the target itself.
  avoid(step, box) {
    const { GAP } = this.constructor
    const nodes = (step.require || []).map((selector) => document.querySelector(selector)).filter(Boolean)
    const groups = nodes.map((node) => node.parentElement?.querySelector("label") ? node.parentElement : node)
    const boxes = groups.length ? groups.map((node) => node.getBoundingClientRect()) : (box ? [ box ] : [])

    return boxes.map((b) => ({ top: b.top - GAP, left: b.left - GAP, bottom: b.bottom + GAP, right: b.right + GAP }))
  }

  // Tries the asked-for side, its opposite, then the rest; each position is
  // clamped to the viewport and the first that clears every avoided box
  // wins. If none clear, the one covering the least is used.
  place(side, box, avoid) {
    const { GAP } = this.constructor
    const card = this.cardTarget.getBoundingClientRect()
    const set = (at) => {
      this.cardTarget.style.top = `${at.top}px`
      this.cardTarget.style.left = `${at.left}px`
    }

    if (!box) {
      set({ top: (innerHeight - card.height) / 2, left: (innerWidth - card.width) / 2 })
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
      const at = { top: clamp(raw.top, card.height, innerHeight), left: clamp(raw.left, card.width, innerWidth) }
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

  // --- Leaving -----------------------------------------------------------

  // "Seen" is recorded server-side (survives across browsers). The overlay
  // closes regardless of whether the request succeeds, so a failed POST
  // can't lock the screen.
  finish() {
    document.documentElement.classList.remove("tour-locked")
    this.element.remove()
    this.markSeen().then(() => this.redrawBoard())
  }

  // POST, not a GET write, so a link prefetch can't mark the tour seen.
  // Idempotent server-side, so recording twice is harmless.
  markSeen() {
    return fetch(this.seenUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      credentials: "same-origin"
    }).catch(() => {})
  }

  // Re-fetches the quest board frame (cheaper than reloading the page) so it
  // reflects the "Complete the tutorial" quest just completed.
  redrawBoard() {
    const frame = document.getElementById("quest_board")

    if (frame && this.hasBoardUrlValue) frame.src = this.boardUrlValue
  }
}
