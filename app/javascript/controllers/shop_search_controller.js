import { Controller } from "@hotwired/stimulus"

const DIRECTIONS = { price_asc: 1, price_desc: -1 }

export default class extends Controller {
  static targets = ["input", "item", "empty", "sort"]

  connect() {
    this.scheduleReorder()
  }

  itemTargetConnected(item) {
    if (item.dataset.order === undefined) {
      item.dataset.order = [...item.parentElement.children].indexOf(item)
      this.scheduleReorder()
    }
    this.filter()
  }

  sort() {
    this.reorder()
    this.element.querySelectorAll("a.view-switch__option").forEach((link) => link.href = this.withSort(link.href))
    history.replaceState(history.state, "", this.withSort(window.location.href))
  }

  filter() {
    const query = this.inputTarget.value.trim().toLowerCase()

    this.itemTargets.forEach((item) => {
      item.hidden = query !== "" && !item.dataset.name.includes(query)
    })

    this.emptyTargets.forEach((empty) => {
      const panel = empty.closest("[role=tabpanel]")
      empty.hidden = [...panel.querySelectorAll("[data-shop-search-target=item]")].some((item) => !item.hidden)
    })
  }

  scheduleReorder() {
    if (this.reorderQueued) return
    this.reorderQueued = true
    queueMicrotask(() => {
      this.reorderQueued = false
      this.reorder()
    })
  }

  reorder() {
    if (!this.hasSortTarget) return
    const direction = DIRECTIONS[this.sortTarget.value]
    const lists = new Set(this.itemTargets.map((item) => item.parentElement))

    lists.forEach((list) => {
      const items = this.itemTargets.filter((item) => item.parentElement === list)
      items.sort((a, b) => (direction && this.comparePrice(a, b, direction)) || a.dataset.order - b.dataset.order)
      list.append(...items)
    })
  }

  comparePrice(a, b, direction) {
    const priceA = a.dataset.price === "" ? null : Number(a.dataset.price)
    const priceB = b.dataset.price === "" ? null : Number(b.dataset.price)
    if (priceA === priceB) return 0
    if (priceA === null) return 1
    if (priceB === null) return -1
    return (priceA - priceB) * direction
  }

  withSort(href) {
    const url = new URL(href)
    const value = this.sortTarget.value
    value ? url.searchParams.set("sort", value) : url.searchParams.delete("sort")
    return url.toString()
  }
}
