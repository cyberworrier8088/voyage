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

    // `block: "nearest"`, not "center": on a one-window-tall page, "center"
    // would scroll an already-visible target off its own bottom edge.
    if (this.offscreen(step.node)) step.node.scrollIntoView({ block: "nearest", inline: "nearest" })
    const box = step.node?.getBoundingClientRect()

    this.ringTarget.hidden = !box
    this.element.classList.toggle("tour--whole", !box)
    if (box) {
      Object.assign(this.ringTarget.style, {
        top: `${box.top - PAD}px`,
        left: `${box.left - PAD}px`,
        width: `${box.width + PAD * 2}px`,
        height: `${box.height + PAD * 2}px`
      })
    }

    this.say(step)
    this.backTarget.hidden = this.index === 0
    this.nextTarget.textContent = this.index + 1 === this.steps.length ? "Done" : "Next"
    this.nextTarget.hidden = this.held
    this.skipTarget.hidden = this.held
    this.element.classList.toggle("tour--open", this.open)
    this.syncNext()

    this.place(step.place, box)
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

  offscreen(node) {
    if (!node) return false

    const box = node.getBoundingClientRect()
    return box.top < 0 || box.bottom > innerHeight
  }

  // Tries each side in order and takes the first that clears the target
  // (clamped to viewport); if none clear it, picks the side covering the
  // least of the target rather than clamping onto the target itself.
  place(side, box) {
    const { GAP } = this.constructor
    const card = this.cardTarget.getBoundingClientRect()

    if (!box) {
      this.cardTarget.style.top = `${(innerHeight - card.height) / 2}px`
      this.cardTarget.style.left = `${(innerWidth - card.width) / 2}px`
      return
    }

    const attempt = (where) => {
      let top, left

      if (where === "right") { top = box.top; left = box.right + GAP }
      else if (where === "left") { top = box.top; left = box.left - card.width - GAP }
      else if (where === "top") { top = box.top - card.height - GAP; left = box.left }
      else { top = box.bottom + GAP; left = box.left }

      return {
        top: clamp(top, card.height, innerHeight),
        left: clamp(left, card.width, innerWidth)
      }
    }

    // Does the card at this position sit on the target (gap included)?
    const covers = (at) => at.top < box.bottom + GAP && at.top + card.height > box.top - GAP &&
                           at.left < box.right + GAP && at.left + card.width > box.left - GAP

    // How much of the target the card would sit on, for ranking the positions
    // when none of them are clean.
    const covered = (at) => {
      const height = Math.min(at.top + card.height, box.bottom + GAP) -
                     Math.max(at.top, box.top - GAP)
      const width = Math.min(at.left + card.width, box.right + GAP) -
                    Math.max(at.left, box.left - GAP)
      return Math.max(0, height) * Math.max(0, width)
    }

    const set = (at) => {
      this.cardTarget.style.top = `${at.top}px`
      this.cardTarget.style.left = `${at.left}px`
    }

    const sides = [ ...new Set([side, "bottom", "top", "right", "left"]) ]
    let best = null

    for (const where of sides) {
      const at = attempt(where)
      if (!covers(at)) return set(at)

      const area = covered(at)
      if (!best || area < best.area) best = { ...at, area }
    }

    set(best)
  }

  // --- Leaving -----------------------------------------------------------

  // "Seen" is recorded server-side (survives across browsers). The overlay
  // closes regardless of whether the request succeeds, so a failed POST
  // can't lock the screen.
  finish() {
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
