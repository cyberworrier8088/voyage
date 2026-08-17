import { Controller } from "@hotwired/stimulus"

// A dialog that really is one: it covers the screen, the page behind it is not
// meant to be used, and the only way on is through it.
//
// `aria-modal="true"` is a promise to assistive technology that nothing outside
// this element exists. Making that promise without keeping it is worse than not
// making it: a screen reader hides the page, the keyboard does not, and Tab
// walks somebody out of the dialog into a form their reader has been told is
// not there. This controller keeps the promise on both sides — `inert` for the
// pointer and the reader, a wrap on Tab for the keyboard.
//
// The walkthrough is deliberately *not* one of these. It asks you to press
// things on the page underneath, so it is a pointer at the page rather than a
// cover over it, and it does not claim to be modal.
const FOCUSABLE = [
  "a[href]",
  "button:not(:disabled)",
  "input:not(:disabled):not([type=hidden])",
  "select:not(:disabled)",
  "textarea:not(:disabled)",
  "[tabindex]:not([tabindex='-1'])"
].join(", ")

export default class extends Controller {
  connect() {
    this.returnTo = document.activeElement
    this.sealed = []
    this.seal()

    // The dialog itself when it holds no controls, so the reader starts inside
    // it either way rather than at the top of a page it cannot see.
    const first = this.focusables[0] || this.element
    if (first === this.element) this.element.tabIndex = -1
    first.focus()

    this.element.addEventListener("keydown", this.onKeydown)
    // `inert` is a reflected attribute, so sealing writes it into the DOM.
    // Turbo photographs the page on the way out and `disconnect` runs after
    // the shutter, which would file a copy of this page with the whole thing
    // behind the dialog still inert and nothing left alive to undo it.
    document.addEventListener("turbo:before-cache", this.unseal)
  }

  disconnect() {
    this.element.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("turbo:before-cache", this.unseal)
    this.unseal()
    // Only if the dialog still holds the keyboard. Both of these close by
    // navigating, and stealing focus back onto a node the browser is about to
    // discard is worse than leaving it where the new page put it.
    if (this.element.contains(document.activeElement)) this.returnTo?.focus?.()
  }

  get focusables() {
    return Array.from(this.element.querySelectorAll(FOCUSABLE))
      .filter((node) => node.offsetParent !== null || node === document.activeElement)
  }

  // Everything that is not an ancestor of this dialog, marked `inert`: one walk
  // up to `<body>`, marking the siblings at each floor. Ancestors themselves
  // are left alone, because `inert` inherits and marking one would take the
  // dialog with it. Only nodes this controller set are cleared again, so a
  // wrapper that was already inert for its own reasons stays that way.
  seal() {
    for (let node = this.element; node && node !== document.body; node = node.parentElement) {
      for (const sibling of node.parentElement?.children || []) {
        if (sibling === node || sibling.inert) continue
        sibling.inert = true
        this.sealed.push(sibling)
      }
    }
  }

  unseal = () => {
    this.sealed.forEach((node) => (node.inert = false))
    this.sealed = []
  }

  // `inert` already keeps Tab out of the page, so this only closes the loop at
  // the two ends: without it, Tab off the last control lands in the browser
  // chrome and the way back in is not obvious.
  onKeydown = (event) => {
    if (event.key !== "Tab") return

    const stops = this.focusables
    if (stops.length === 0) return event.preventDefault()

    const edge = event.shiftKey ? stops[0] : stops[stops.length - 1]
    if (document.activeElement !== edge) return

    event.preventDefault()
    ;(event.shiftKey ? stops[stops.length - 1] : stops[0]).focus()
  }
}
