import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["svg", "guide", "dot", "tip", "title", "value"]
  static values = { points: Object }

  connect() {
    this.points = this.pointsValue
  }

  point(event) {
    const { xs } = this.points
    const box = this.svgTarget.getBoundingClientRect()
    if (!box.width) return

    const x = ((event.clientX - box.left) / box.width) * this.svgTarget.viewBox.baseVal.width
    const span = xs.at(-1) - xs[0]
    const index = span ? Math.round(((x - xs[0]) / span) * (xs.length - 1)) : 0
    this.#show(index, event.clientY)
  }

  step(event) {
    const delta = { ArrowLeft: -1, ArrowRight: 1 }[event.key]
    if (!delta) return

    event.preventDefault()
    this.#show((this.index ?? this.points.xs.length - 1) + delta)
  }

  focus() {
    if (this.index === undefined) this.#show(this.points.xs.length - 1)
  }

  clear() {
    this.index = undefined
    this.element.classList.remove("is-active")
  }

  #show(wanted, clientY) {
    const { xs, labels, series } = this.points
    if (!xs.length) return

    const index = Math.min(Math.max(wanted, 0), xs.length - 1)
    this.index = index
    this.guideTarget.setAttribute("x1", xs[index])
    this.guideTarget.setAttribute("x2", xs[index])
    this.titleTarget.textContent = labels[index] ?? ""
    series.forEach((line, n) => {
      const dot = this.dotTargets[n]
      const y = line.ys[index]
      this.valueTargets[n].textContent = line.values[index] ?? "—"
      // An attribute on the dot outranks the group's inherited visibility, so it is removed, not set to visible.
      if (y == null) return dot.setAttribute("visibility", "hidden")
      dot.removeAttribute("visibility")
      dot.setAttribute("cx", xs[index])
      dot.setAttribute("cy", y)
    })
    this.element.classList.add("is-active")
    this.#placeTip(index, clientY)
  }

  #placeTip(index, clientY) {
    const figure = this.element.getBoundingClientRect()
    const box = this.svgTarget.getBoundingClientRect()
    const tip = this.tipTarget
    const half = tip.offsetHeight / 2
    const top = clientY === undefined ? figure.height / 2 : clientY - figure.top
    const left = box.left - figure.left + (this.points.xs[index] / this.svgTarget.viewBox.baseVal.width) * box.width

    tip.style.left = `${left}px`
    tip.style.top = `${Math.min(Math.max(top, half), Math.max(figure.height - half, half))}px`
    tip.classList.toggle("line-chart__tip--flipped", index > (this.points.xs.length - 1) / 2)
  }
}
