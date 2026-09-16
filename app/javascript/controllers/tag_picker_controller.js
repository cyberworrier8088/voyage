import { Controller } from "@hotwired/stimulus"

// The "+" button on a submission that opens the reviewer picker: a search
// box over a checkbox list, saved as a whole with the form's own submit.
// Filtering is client-side, the list is every reviewer and admin.
export default class extends Controller {
  static targets = ["button", "panel", "search", "option", "empty"]

  connect() {
    document.addEventListener("keydown", this.onKeydown)
    document.addEventListener("click", this.onDocumentClick)
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("click", this.onDocumentClick)
  }

  toggle() {
    this.panelTarget.hidden ? this.open() : this.close()
  }

  open() {
    this.panelTarget.hidden = false
    this.buttonTarget.setAttribute("aria-expanded", "true")
    this.searchTarget.focus()
  }

  // Closing without saving drops any ticks changed since the page loaded, so
  // reopening shows what is actually saved.
  close() {
    if (this.panelTarget.hidden) return
    this.panelTarget.hidden = true
    this.buttonTarget.setAttribute("aria-expanded", "false")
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

  onKeydown = (event) => {
    if (event.key !== "Escape" || this.panelTarget.hidden) return
    this.close()
    this.buttonTarget.focus()
  }

  onDocumentClick = (event) => {
    if (this.panelTarget.hidden || this.element.contains(event.target)) return
    this.close()
  }
}
