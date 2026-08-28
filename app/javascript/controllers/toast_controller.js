import { Controller } from "@hotwired/stimulus"

// One controller per notification. Removal is immediate, not animated:
// waiting on `animationend` never fires under reduced-motion, which would
// make dismiss silently do nothing. No auto-dismiss either — some toasts
// carry a failure the reader needs to read.
export default class extends Controller {
  dismiss() {
    this.element.remove()
  }
}
