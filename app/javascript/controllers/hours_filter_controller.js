import { Controller } from "@hotwired/stimulus"

// Narrows the hours breakdown to one linked Hackatime project.
//
// Client side on purpose: the numbers are already on the page, and a reviewer
// flicking between two projects to see where the AI time sits should not be
// waiting on a request to find out.
export default class extends Controller {
  static targets = ["row", "select", "aiSummary"]

  filter() {
    const wanted = this.selectTarget.value

    this.rowTargets.forEach((row) => {
      row.hidden = wanted !== "" && row.dataset.name !== wanted
    })

    this.#summarise()
  }

  // Recomputed from the rows still showing, so the headline matches what is
  // under it rather than the whole project.
  #summarise() {
    if (!this.hasAiSummaryTarget) return

    const shown = this.rowTargets.filter((row) => !row.hidden)
    const seconds = shown.reduce((sum, row) => sum + Number(row.dataset.seconds || 0), 0)
    const ai = shown.reduce((sum, row) => sum + Number(row.dataset.aiSeconds || 0), 0)
    const share = seconds === 0 ? 0 : Math.round((ai / seconds) * 100)

    this.aiSummaryTarget.textContent = `${(ai / 3600).toFixed(1)}h · ${share}%`
  }
}
