import { Controller } from "@hotwired/stimulus"

// One controller per notification, so dismissing one cannot take its
// neighbours with it.
//
// Removal is immediate rather than animated out. An exit animation would mean
// waiting on `animationend`, which never fires for someone who has asked for
// reduced motion — and a dismiss button that sometimes does nothing is a worse
// bug than a missing fade. Nothing here auto-dismisses either: half of these
// carry a failure the reader needs to actually read.
export default class extends Controller {
  dismiss() {
    this.element.remove()
  }
}
