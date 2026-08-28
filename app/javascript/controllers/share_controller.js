import { Controller } from "@hotwired/stimulus"

// Share button on a public profile: copies the page's card as an image.
//
// copyCard passes ClipboardItem the fetch *promise*, not an awaited blob —
// Safari drops a clipboard write issued after an await since the user
// gesture has expired by then; Chrome accepts the promise form too. Firefox
// has no ClipboardItem support for images at all, so it falls back to
// copyLink.
export default class extends Controller {
  static targets = ["status"]
  static values = { url: String, card: String }

  copyLink() {
    this.#write(navigator.clipboard.writeText(this.urlValue), "Link copied to your clipboard",
                this.urlValue)
  }

  copyCard() {
    if (typeof ClipboardItem === "undefined" || !navigator.clipboard?.write) {
      this.copyLink()
      return
    }

    const png = fetch(this.cardValue).then((response) => response.blob())
    this.#write(
      navigator.clipboard.write([new ClipboardItem({ "image/png": png })]),
      "Card copied to your clipboard",
      this.urlValue
    )
  }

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
