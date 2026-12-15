import { Controller } from "@hotwired/stimulus"

// The checkboxes live in the dialog but belong to the devlog form, so closing without applying restores them.
// A kind row's radios are disabled unless its timelapse is checked, so only chosen timelapses send a kind.
export default class extends Controller {
  static targets = ["dialog", "choose", "warn", "preview", "box", "kind", "kindError", "privacy"]

  connect() {
    this.syncKinds()
  }

  open() {
    this.saved = this.boxTargets.map((box) => box.checked)
    this.savedKinds = this.radios().map((radio) => radio.checked)
    this.applied = false
    this.step("choose")
    this.dialogTarget.showModal()
  }

  next() {
    const added = this.boxTargets.some((box, i) => box.checked && !this.saved[i])
    this.syncKinds()
    this.privacyTarget.hidden = !added
    this.kindErrorTarget.hidden = true
    added || this.unclassified().length > 0 ? this.step("warn") : this.apply()
  }

  back() {
    this.step("choose")
  }

  apply() {
    if (this.unclassified().length > 0) {
      this.kindErrorTarget.hidden = false
      return
    }
    this.applied = true
    this.dialogTarget.close()
    this.renderPreview()
    this.dispatch("applied")
  }

  kindChosen() {
    if (this.unclassified().length === 0) this.kindErrorTarget.hidden = true
  }

  cancel() {
    this.dialogTarget.close()
  }

  closed() {
    if (this.applied || !this.saved) return
    this.boxTargets.forEach((box, i) => { box.checked = this.saved[i] })
    this.radios().forEach((radio, i) => { radio.checked = this.savedKinds[i] })
    this.syncKinds()
  }

  step(name) {
    this.chooseTarget.hidden = name !== "choose"
    this.warnTarget.hidden = name !== "warn"
  }

  syncKinds() {
    const checked = new Set(this.boxTargets.filter((box) => box.checked).map((box) => box.value))
    this.kindTargets.forEach((row) => {
      const on = checked.has(row.dataset.lapseId)
      row.hidden = !on
      row.querySelectorAll("input[type=radio]").forEach((radio) => { radio.disabled = !on })
    })
  }

  unclassified() {
    return this.kindTargets.filter((row) =>
      !row.hidden && row.dataset.locked !== "true" && !row.querySelector("input[type=radio]:checked"))
  }

  radios() {
    return this.kindTargets.flatMap((row) => [...row.querySelectorAll("input[type=radio]")])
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
