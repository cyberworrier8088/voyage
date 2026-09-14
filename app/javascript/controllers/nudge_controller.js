import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

export default class extends Controller {
  static targets = ["sticker"]
  static values = {
    reach: { type: Number, default: 160 },
    cap: { type: Number, default: 28 }
  }

  connect() {
    this.pushed = new Map()
    this.fine = matchMedia("(hover: hover) and (pointer: fine)").matches && !reducedMotion()
    if (!this.fine) return
    this.element.addEventListener("pointermove", this.move)
    this.element.addEventListener("pointerleave", this.rest)
  }

  disconnect() {
    this.element.removeEventListener("pointermove", this.move)
    this.element.removeEventListener("pointerleave", this.rest)
  }

  move = (event) => {
    for (const sticker of this.stickerTargets) {
      const box = sticker.getBoundingClientRect()
      const [px, py] = this.pushed.get(sticker) || [0, 0]
      const dx = event.clientX - (box.left + box.width / 2 - px)
      const dy = event.clientY - (box.top + box.height / 2 - py)
      const distance = Math.hypot(dx, dy)
      if (distance > 0 && distance < this.reachValue) {
        const push = Math.min(this.capValue, (this.reachValue - distance) * 0.35)
        const nx = -dx / distance * push
        const ny = -dy / distance * push
        this.pushed.set(sticker, [nx, ny])
        sticker.style.translate = `${nx.toFixed(1)}px ${ny.toFixed(1)}px`
      } else if (this.pushed.has(sticker)) {
        this.pushed.delete(sticker)
        sticker.style.translate = ""
      }
    }
  }

  rest = () => {
    this.pushed.clear()
    this.stickerTargets.forEach(sticker => { sticker.style.translate = "" })
  }
}
