import { Controller } from "@hotwired/stimulus"

// aria-modal promises assistive tech nothing outside this exists; screen readers hide the
// page but the keyboard doesn't, so this backs it with `inert` and a Tab wrap.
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

    const first = this.focusables[0] || this.element
    if (first === this.element) this.element.tabIndex = -1
    first.focus()

    this.element.addEventListener("keydown", this.onKeydown)
    // Turbo caches the page before disconnect() runs, so unseal explicitly here
    // or the cached snapshot keeps everything permanently inert.
    document.addEventListener("turbo:before-cache", this.unseal)
  }

  disconnect() {
    this.element.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("turbo:before-cache", this.unseal)
    this.unseal()
    if (this.element.contains(document.activeElement)) this.returnTo?.focus?.()
  }

  get focusables() {
    return Array.from(this.element.querySelectorAll(FOCUSABLE))
      .filter((node) => node.offsetParent !== null || node === document.activeElement)
  }

  // Skips ancestors when sealing siblings inert, since inert inherits down and would take the dialog with it.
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
