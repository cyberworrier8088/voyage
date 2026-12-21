import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["row", "select", "aiSummary"]

  filter() {
    const wanted = this.selectTarget.value

    this.rowTargets.forEach((row) => {
      row.hidden = wanted !== "" && row.dataset.name !== wanted
    })

    this.#summarise()
  }

  #summarise() {
    if (!this.hasAiSummaryTarget) return

    const shown = this.rowTargets.filter((row) => !row.hidden)
    const seconds = shown.reduce((sum, row) => sum + Number(row.dataset.seconds || 0), 0)
    const ai = shown.reduce((sum, row) => sum + Number(row.dataset.aiSeconds || 0), 0)
    const share = seconds === 0 ? 0 : Math.round((ai / seconds) * 100)

    this.aiSummaryTarget.textContent = `${(ai / 3600).toFixed(2)}h · ${share}%`
  }
}
