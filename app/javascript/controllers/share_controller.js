import { Controller } from "@hotwired/stimulus"

// The three buttons under a public profile: copy the link, copy the card as an
// image, save the card.
//
// Every one of them has a working answer without JavaScript except "copy",
// which cannot exist without it; the download is an ordinary <a download> and
// the link itself is on screen as text, so this controller only ever upgrades
// what is already there.
//
// The clipboard is the fiddly one. Two rules decide the shape of `copyCard`:
//
//   1. Safari drops a clipboard write that happens after an await, because the
//      user gesture has expired by the time it lands. The fix is to hand
//      `ClipboardItem` the *promise* rather than the resolved blob, so the
//      write is issued inside the gesture and the data arrives late. Chrome
//      accepts the same form, so there is one path rather than two.
//   2. Firefox has no `ClipboardItem` for images at all. There is nothing to
//      feature-detect our way around, so the button falls back to copying the
//      link, which is the thing somebody wanting to share this actually needs.
export default class extends Controller {
  static targets = ["status"]
  static values = { url: String, card: String }

  copyLink() {
    this.#write(navigator.clipboard.writeText(this.urlValue), "Link copied", this.urlValue)
  }

  copyCard() {
    if (typeof ClipboardItem === "undefined" || !navigator.clipboard?.write) {
      this.copyLink()
      return
    }

    const png = fetch(this.cardValue).then((response) => response.blob())
    this.#write(
      navigator.clipboard.write([new ClipboardItem({ "image/png": png })]),
      "Card copied",
      this.urlValue
    )
  }

  // One place where a promise turns into a message, so a refusal (a page
  // without permission, a browser that says no) says what to do instead of
  // failing silently.
  #write(promise, done, fallback) {
    promise
      .then(() => this.#say(done))
      .catch(() => this.#say(`Copy it by hand: ${fallback}`))
  }

  #say(message) {
    if (!this.hasStatusTarget) return

    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 4000)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
