import { Controller } from "@hotwired/stimulus"

// The checkboxes live in the dialog but belong to the devlog form, so closing without applying restores them.
export default class extends Controller {
  static targets = ["dialog", "choose", "warn", "preview", "box"]

  open() {
    this.saved = this.boxTargets.map((box) => box.checked)
    this.applied = false
    this.step("choose")
    this.dialogTarget.showModal()
  }

  next() {
    const added = this.boxTargets.some((box, i) => box.checked && !this.saved[i])
    added ? this.step("warn") : this.apply()
  }

  back() {
    this.step("choose")
  }

  apply() {
    this.applied = true
    this.dialogTarget.close()
    this.renderPreview()
    this.dispatch("applied")
  }

  cancel() {
    this.dialogTarget.close()
  }

  closed() {
    if (this.applied || !this.saved) return
    this.boxTargets.forEach((box, i) => { box.checked = this.saved[i] })
  }

  step(name) {
    this.chooseTarget.hidden = name !== "choose"
    this.warnTarget.hidden = name !== "warn"
  }

  renderPreview() {
    const chips = this.boxTargets.filter((box) => box.checked).map((box) => {
      const item = box.closest(".lapse-pick__item")
      const chip = document.createElement("li")
      chip.className = "lapse-chip"
      chip.append(item.querySelector(".lapse-thumb").cloneNode(true))
      const name = document.createElement("span")
      name.className = "lapse-chip__name"
      name.textContent = item.querySelector(".lapse-pick__name").textContent
      chip.append(name)
      return chip
    })
    this.previewTarget.replaceChildren(...chips)
    this.previewTarget.hidden = chips.length === 0
  }
}
