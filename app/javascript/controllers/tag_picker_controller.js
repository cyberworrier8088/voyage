import { Controller } from "@hotwired/stimulus"

// The "+" button on a submission that opens the reviewer picker: a search
// box over a checkbox list in a native dialog, saved as a whole with the
// form's own submit. Filtering is client-side, the list is every reviewer
// and admin.
export default class extends Controller {
  static targets = ["panel", "search", "option", "empty"]

  open() {
    this.panelTarget.showModal()
    this.searchTarget.focus()
  }

  // Closing without saving drops any ticks changed since the page loaded, so
  // reopening shows what is actually saved.
  reset() {
    this.searchTarget.form.reset()
    this.filter()
  }

  filter() {
    const query = this.searchTarget.value.trim().toLowerCase()
    let shown = 0

    this.optionTargets.forEach((option) => {
      const match = query === "" || option.dataset.name.includes(query)
      option.hidden = !match
      if (match) shown += 1
    })

    this.emptyTarget.hidden = shown > 0
  }
}
