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
  static targets = ["ring", "card", "title", "body", "count", "back", "next"]
  static values = { steps: Array, seenUrl: String }

  // Room between the ring and the thing it rings, and between the card and
  // everything else.
  static PAD = 8
  static GAP = 14

  connect() {
    // A step whose target is not on this page is dropped rather than drawn
    // pointing at nothing. A renamed class costs a shorter tour.
    this.steps = this.stepsValue
      .map((step) => ({ ...step, node: document.querySelector(step.target) }))
      .filter((step) => step.node)

    if (this.steps.length === 0) return this.finish()

    this.index = 0
    this.element.hidden = false
    this.draw()

    addEventListener("resize", this.draw)
    addEventListener("scroll", this.draw, true)
    document.addEventListener("keydown", this.onKeydown)
  }

  disconnect() {
    removeEventListener("resize", this.draw)
    removeEventListener("scroll", this.draw, true)
    document.removeEventListener("keydown", this.onKeydown)
  }

  next() {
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
    if (event.key === "Escape") this.finish()
  }

  // --- Drawing -----------------------------------------------------------

  draw = () => {
    const step = this.steps[this.index]
    const { PAD } = this.constructor

    // Instant, not smooth: a tour that slides the page under you on every
    // click is a tour you have to wait for.
    step.node.scrollIntoView({ block: "center", inline: "nearest" })
    const box = step.node.getBoundingClientRect()

    Object.assign(this.ringTarget.style, {
      top: `${box.top - PAD}px`,
      left: `${box.left - PAD}px`,
      width: `${box.width + PAD * 2}px`,
      height: `${box.height + PAD * 2}px`
    })

    this.titleTarget.textContent = step.title
    this.bodyTarget.textContent = step.body
    this.countTarget.textContent = `${this.index + 1} of ${this.steps.length}`
    this.backTarget.hidden = this.index === 0
    this.nextTarget.textContent = this.index + 1 === this.steps.length ? "Done" : "Next"

    this.place(step.place, box)
  }

  // Beside the target where there is room, and clamped to the viewport where
  // there is not. A card half off the screen is worse than a card in the
  // wrong corner.
  place(side, box) {
    const { GAP } = this.constructor
    const card = this.cardTarget.getBoundingClientRect()
    let top = box.top
    let left = box.left

    if (side === "right") left = box.right + GAP
    else if (side === "left") left = box.left - card.width - GAP
    else top = box.bottom + GAP

    if (top + card.height > innerHeight) top = box.top - card.height - GAP

    this.cardTarget.style.top = `${clamp(top, card.height, innerHeight)}px`
    this.cardTarget.style.left = `${clamp(left, card.width, innerWidth)}px`
  }

  // --- Leaving -----------------------------------------------------------

  // Marked seen on the server, because "has this person been shown round" is a
  // fact about them and not about the browser they happened to use. The
  // overlay goes whatever the request does: a tour that will not close because
  // a POST failed is a locked screen.
  finish() {
    this.element.remove()

    fetch(this.seenUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      credentials: "same-origin"
    }).catch(() => {})
  }
}
