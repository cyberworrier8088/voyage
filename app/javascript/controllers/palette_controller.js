import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static targets = ["input", "results", "pages", "row", "page"]
  static values = { url: String }

  connect() {
    this.keydown = (event) => this.shortcut(event)
    document.addEventListener("keydown", this.keydown)
    this.beforeCache = () => this.close()
    document.addEventListener("turbo:before-cache", this.beforeCache)
    this.cache = new Map()
  }

  disconnect() {
    document.removeEventListener("keydown", this.keydown)
    document.removeEventListener("turbo:before-cache", this.beforeCache)
    this.abort?.abort()
  }

  shortcut(event) {
    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
      event.preventDefault()
      this.element.hidden ? this.open() : this.close()
    } else if (event.key === "Escape" && !this.element.hidden) {
      this.close()
    }
  }

  openFrom(event) {
    if (!this.element.hidden || !event.target.closest?.("[data-palette-open]")) return
    event.preventDefault()
    this.open()
  }

  open() {
    this.opener = document.activeElement
    this.element.hidden = false
    this.inputTarget.value = ""
    this.resultsTarget.innerHTML = ""
    this.filterPages("")
    this.select(0)
    this.inputTarget.focus()
  }

  close() {
    this.element.hidden = true
    this.abort?.abort()
    clearTimeout(this.timer)
    this.opener?.focus?.()
    this.opener = null
  }

  closeBackdrop(event) {
    if (event.target === this.element) this.close()
  }

  search() {
    const q = this.inputTarget.value.trim()
    this.filterPages(q)
    clearTimeout(this.timer)

    if (q.length < 2 && !/^\d+$/.test(q)) {
      this.abort?.abort()
      this.resultsTarget.innerHTML = ""
      this.select(0)
      return
    }

    if (this.cache.has(q)) {
      this.render(this.cache.get(q))
      return
    }

    this.timer = setTimeout(() => this.fetch(q), 150)
  }

  async fetch(q) {
    this.abort?.abort()
    this.abort = new AbortController()

    try {
      const response = await fetch(`${this.urlValue}?q=${encodeURIComponent(q)}`, {
        headers: { Accept: "text/html" }, redirect: "manual", signal: this.abort.signal
      })
      if (!response.ok) return

      const html = await response.text()
      this.cache.set(q, html)
      if (this.cache.size > 20) this.cache.delete(this.cache.keys().next().value)
      // Only paint if the input still says what we asked about.
      if (this.inputTarget.value.trim() === q) this.render(html)
    } catch (error) {
      if (error.name !== "AbortError") throw error
    }
  }

  render(html) {
    this.resultsTarget.innerHTML = html
    this.select(0)
  }

  filterPages(q) {
    const term = q.toLowerCase()
    this.pageTargets.forEach((row) => {
      row.hidden = term !== "" && !row.dataset.paletteLabel.includes(term)
    })
  }

  // Stopped here so the map's key shortcuts (T for chat, arrows, space) never see typing in the palette.
  navigate(event) {
    event.stopPropagation()
    this.shortcut(event)
    const rows = this.visibleRows()
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      if (rows.length === 0) return
      const step = event.key === "ArrowDown" ? 1 : -1
      this.select((this.index + step + rows.length) % rows.length)
    } else if (event.key === "Enter") {
      event.preventDefault()
      const row = rows[this.index]
      if (row) {
        this.close()
        Turbo.visit(row.href)
      }
    }
  }

  select(index) {
    this.index = index
    this.visibleRows().forEach((row, i) => {
      row.setAttribute("aria-selected", i === index ? "true" : "false")
      if (i === index) row.scrollIntoView({ block: "nearest" })
    })
  }

  visibleRows() {
    return this.rowTargets.filter((row) => !row.hidden)
  }
}
