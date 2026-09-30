import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["template", "rows"]

  connect() {
    this.markEnds()
  }

  add(event) {
    event.preventDefault()
    const html = this.templateTarget.innerHTML.replaceAll("NEW_RECORD", Date.now())
    this.rowsTarget.insertAdjacentHTML("beforeend", html)
    this.renumber()
  }

  // A new row disappears; a persisted one is marked _destroy and hidden so the
  // server does the actual delete on save.
  remove(event) {
    event.preventDefault()
    const row = event.target.closest("[data-nested-form-row]")
    if (row.dataset.newRecord === "true") {
      row.remove()
    } else {
      row.querySelector("input[name$='[_destroy]']").value = "1"
      row.hidden = true
    }
    this.renumber()
  }

  moveUp(event) {
    this.move(event, -1)
  }

  moveDown(event) {
    this.move(event, 1)
  }

  move(event, delta) {
    event.preventDefault()
    const row = event.target.closest("[data-nested-form-row]")
    const rows = this.visibleRows()
    const neighbour = rows[rows.indexOf(row) + delta]
    if (!neighbour) return

    delta < 0 ? neighbour.before(row) : neighbour.after(row)
    this.renumber()

    const button = event.currentTarget
    const other = row.querySelector(delta < 0 ? "[data-nested-form-down]" : "[data-nested-form-up]")
    ;(button.disabled ? other : button).focus()
  }

  visibleRows() {
    return [...this.rowsTarget.querySelectorAll("[data-nested-form-row]")].filter((row) => !row.hidden)
  }

  renumber() {
    this.visibleRows().forEach((row, index) => {
      row.querySelector("[data-nested-form-position]").value = index + 1
      row.querySelector("[data-nested-form-number]").textContent = index + 1
    })
    this.markEnds()
    this.element.dispatchEvent(new Event("change", { bubbles: true }))
  }

  markEnds() {
    const rows = this.visibleRows()
    rows.forEach((row, index) => {
      row.querySelector("[data-nested-form-up]").disabled = index === 0
      row.querySelector("[data-nested-form-down]").disabled = index === rows.length - 1
    })
  }
}
