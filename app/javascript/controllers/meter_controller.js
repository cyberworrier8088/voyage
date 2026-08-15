import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

// A meter that fills to where it already is.
//
// The fill is rendered by the server as an inline custom property, so the meter
// is correct with no JavaScript at all. All this does is take it to zero for one
// frame and let the CSS transition carry it back, which is why a dead or slow
// controller leaves the right number on screen rather than an empty track — the
// failure mode of a meter that animates *up to* a value is a bar stuck at
// nothing, and that is a lie about a score.
//
// It scales rather than resizes: a page of meters each animating `width` is a
// layout pass per frame per meter. See the `.meter__fill` rule.
export default class extends Controller {
  static targets = [ "fill" ]
  static values = { fill: String }

  connect() {
    if (!this.hasFillTarget || reducedMotion()) return

    const target = this.fillValue || getComputedStyle(this.element).getPropertyValue("--meter-fill")

    this.fillTarget.style.transform = "scaleX(0)"
    // Two frames, not one. A single frame is enough for the style to be
    // computed but not reliably enough for the browser to have painted it, and
    // an unpainted starting value is a transition that never runs.
    requestAnimationFrame(() => {
      this.frame = requestAnimationFrame(() => {
        this.fillTarget.style.transform = `scaleX(${target})`
      })
    })
  }

  disconnect() {
    if (this.frame) cancelAnimationFrame(this.frame)
    // Whatever happens, it ends where the server put it.
    if (this.hasFillTarget) this.fillTarget.style.transform = ""
  }
}
