import { Controller } from "@hotwired/stimulus"

// How close to the edge of the window the card is allowed to sit.
const EDGE = 8
const clamp = (value, size, extent) => Math.max(EDGE, Math.min(value, extent - size - EDGE))

// The one-time walk round the home screen.
//
// The dark half is a single enormous box-shadow on the ring rather than four
// rectangles around a hole: one element to measure, one element to move, and
// the hole is always exactly the ring. The shade underneath it is transparent
// and exists only to swallow clicks meant for the page behind.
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
    // What `draw` last wrote the card's words for. `draw` also runs on every
    // scroll and resize, where the step has not changed and the text must not
    // be rewritten: rewriting it moves the keyboard and, on a page the reader
    // is scrolling, would re-announce the same step on every frame of it.
    this.said = null
    this.element.hidden = false
    this.draw()

    // Coalesced onto a frame, and passive. `draw` measures the target, writes
    // the ring, then measures the card again to place it: a read, a write and
    // a read, which is a forced reflow the browser has to resolve on the spot.
    // Once per scroll event that is two layouts per event while a finger is
    // moving; once per frame it is two layouts per frame, which is the floor.
    addEventListener("resize", this.schedule)
    addEventListener("scroll", this.schedule, { capture: true, passive: true })
    document.addEventListener("keydown", this.onKeydown)
    // On the page rather than on the fields themselves: `input` bubbles, and a
    // listener per required field would have to be rewired on every step.
    document.addEventListener("input", this.syncNext)
    // The page under the tour can gain and lose the things the tour points at.
    // Connecting Hackatime is the one that does it: the button the walk is
    // holding on goes, and the list it wants next arrives in its place.
    document.addEventListener("tour:changed", this.rebuild)

    // A walk that counts as read the moment it is on screen. Without this it
    // is only recorded by `finish`, so leaving the page part way through means
    // being shown it all over again on the next visit.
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

  // A step with no target is a card in the middle of the screen, pointing at
  // nothing on purpose: that is the hello. A step that *has* a target and
  // cannot find it is dropped, so a renamed class costs a shorter tour, and a
  // step for a state the page is not in costs nothing at all.
  resolve() {
    return this.stepsValue
      .map((step) => ({ ...step, node: step.target ? document.querySelector(step.target) : null }))
      .filter((step) => step.node || !step.target)
  }

  // Work out the walk again against the page as it is now, and stay where we
  // were. Held by its selector rather than by its number, because the whole
  // reason for rebuilding is that the numbers have moved. When the step being
  // stood on is the one that just went away, the index stays put, which lands
  // on whatever took its place.
  rebuild = () => {
    const here = this.steps[this.index]?.target

    this.steps = this.resolve()
    if (this.steps.length === 0) return this.finish()

    const found = this.steps.findIndex((step) => step.target === here)
    this.index = found >= 0 ? found : Math.min(this.index, this.steps.length - 1)
    // The number can land on itself while the step under it is a different
    // one, which is the whole reason for rebuilding, so the words are always
    // rewritten here rather than trusted to have not changed.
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

  // A step nobody can walk past: the way on is to press the thing it is
  // pointing at. The shade stops swallowing clicks so that press can land,
  // and Skip, Next and Escape all go for the length of it.
  get held() {
    return Boolean(this.steps[this.index]?.hold)
  }

  // Fields this step wants something in before it will let go of Next. The
  // rule is "not empty", not "valid": the form is still the thing that judges
  // an answer, and a walkthrough that argues with what somebody typed is a
  // walkthrough they close.
  get required() {
    return (this.steps[this.index]?.require || [])
      .map((selector) => document.querySelector(selector))
      .filter(Boolean)
  }

  get blocked() {
    return this.required.some((field) => field.value.trim() === "")
  }

  // Held and blocked steps both need the page underneath to answer a press,
  // because on both of them what happens next happens down there. `open: true`
  // is the third case, for a step that is only pointing at something but is
  // pointing at something you have to be able to use: a list you scroll, or
  // boxes you tick. The shade swallows the wheel as readily as it swallows a
  // click, so a scrollable target under it looks broken rather than covered.
  get open() {
    return this.held || this.required.length > 0 || Boolean(this.steps[this.index]?.open)
  }

  syncNext = () => {
    const blocked = this.blocked

    this.nextTarget.disabled = blocked
    this.hintTarget.hidden = !blocked
  }

  // --- Drawing -----------------------------------------------------------

  // One redraw per frame however many events asked for it. Everything that
  // moves the page, scroll and resize alike, comes through here; everything that
  // changes the step calls `draw` directly, because a step change should land
  // on the frame it happened rather than the one after it.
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

    // Only when the thing is actually off the screen, and only far enough to
    // put it back on: `block: "center"` on something already in view still
    // scrolls, and on the home screen, which is exactly one window tall, that
    // meant scrolling the page off its own bottom edge to centre a board that
    // was in front of you the whole time.
    if (this.offscreen(step.node)) step.node.scrollIntoView({ block: "nearest", inline: "nearest" })
    const box = step.node?.getBoundingClientRect()

    // No target, no hole: the ring goes, and the dark it was casting moves to
    // the shade instead, so the whole screen is under it.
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

  // The words of a step, written once when the step becomes the one being
  // stood on. The card takes the keyboard with them: it is a dialog with a
  // name, so landing on it reads the step out, and Skip, Back and Next are the
  // next things under the hand. Held steps are the exception, because what they want
  // pressed is on the page behind, and pulling focus off it every time that
  // page scrolls would be taking the keyboard away from the task.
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

  // Beside the target where there is room, and clamped to the viewport where
  // there is not. A card half off the screen is worse than a card in the
  // wrong corner.
  //
  // The clamp alone used to be the whole story, and on a small window it put
  // the card on top of the very thing it was pointing at: a "left" card with
  // no room on the left was pushed back on to the panel, over the fields the
  // step wants pressed or ticked, under a shade that swallows clicks. So now
  // every side gets a turn, the first one that clears the target wins, and
  // when the window is too small for any side to clear it, the side covering
  // the least of the target does.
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

  // Marked seen on the server, because "has this person been shown round" is a
  // fact about them and not about the browser they happened to use. The
  // overlay goes whatever the request does: a tour that will not close because
  // a POST failed is a locked screen.
  finish() {
    this.element.remove()
    this.markSeen().then(() => this.redrawBoard())
  }

  // A POST rather than a write on the page's own GET, so a link prefetch
  // cannot spend somebody's walk before they have seen it. Recording it twice
  // is free: the controller no-ops once the column is set.
  markSeen() {
    return fetch(this.seenUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      credentials: "same-origin"
    }).catch(() => {})
  }

  // Being shown round is what pays for the "Complete the tutorial" quest, and
  // the board behind this overlay was drawn before that entry existed, so the
  // card it is sitting on still reads 0 of 1. Asking for the board again is
  // cheaper than reloading the page, and the walkthroughs on the submission
  // pages find no frame here and leave a half-written form alone.
  redrawBoard() {
    const frame = document.getElementById("quest_board")

    if (frame && this.hasBoardUrlValue) frame.src = this.boardUrlValue
  }
}
