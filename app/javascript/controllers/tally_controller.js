import { Controller } from "@hotwired/stimulus"

// A number that counts up to itself when the screen arrives.
//
// Games do not print a total, they run one up, because a number that climbs
// reads as something that was earned and a number that is simply there reads
// as a field in a database. Nothing about the value depends on this: the
// server renders the final text and this controller's last act is to put that
// exact string back, character for character, so a stalled or dead controller
// leaves the correct number on screen rather than a rounded approximation of
// it.
export default class extends Controller {
  connect() {
    // Whatever the server said, kept verbatim. This is what lands at the end
    // of the run and what a disconnect mid-count restores.
    this.final = this.element.textContent

    const parsed = this.parse(this.final)
    if (!parsed || this.stillProse) return

    this.parsed = parsed
    this.start = null
    // Says out loud that this one is counting. The decision not to count is
    // otherwise invisible, because a number that was never animated and a number
    // that finished animating are the same DOM, so without this there is no way to
    // tell whether reduced motion was honoured or whether the test simply
    // arrived late.
    this.element.dataset.tallyCounting = ""
    this.frame = requestAnimationFrame(this.tick)
  }

  disconnect() {
    if (this.frame) cancelAnimationFrame(this.frame)
    delete this.element.dataset.tallyCounting
    this.element.textContent = this.final
  }

  // Anything that is not a number stays what it is: "—", "Open", a date. The
  // affix groups carry a "h" or a currency symbol along for the ride so the
  // unit does not pop into existence at the end of the run.
  parse(text) {
    const match = text.trim().match(/^(\D*?)([\d,]+(?:\.\d+)?)(\D*)$/)
    if (!match) return null

    const [, prefix, digits, suffix] = match
    const target = Number(digits.replace(/,/g, ""))
    if (!Number.isFinite(target) || target === 0) return null

    return { prefix, suffix, target, decimals: (digits.split(".")[1] || "").length }
  }

  // Someone who has asked for less motion has asked for this too: a number
  // that flickers through forty values is motion whether or not anything
  // moves across the screen.
  get stillProse() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  tick = (now) => {
    if (this.start === null) this.start = now

    // Fast out, slow in, same shape as `--ease-key`: most of the count is
    // over before you have focused on it, and the last few numbers land one
    // at a time, which is the part that reads as a total settling.
    const progress = Math.min((now - this.start) / DURATION, 1)
    const eased = 1 - Math.pow(1 - progress, 3)
    const { prefix, suffix, target, decimals } = this.parsed

    this.element.textContent = `${prefix}${this.format(target * eased, decimals)}${suffix}`

    if (progress < 1) {
      this.frame = requestAnimationFrame(this.tick)
    } else {
      // Never the formatter's idea of the number, always the server's.
      this.element.textContent = this.final
      delete this.element.dataset.tallyCounting
    }
  }

  format(value, decimals) {
    return value.toLocaleString(undefined, {
      minimumFractionDigits: decimals,
      maximumFractionDigits: decimals
    })
  }
}

// Long enough to be watchable, short enough that a dashboard of four is not a
// cutscene. `--dur-travel` is 260ms and this is deliberately slower: that one
// is for something crossing a distance, and this is a count.
const DURATION = 650
