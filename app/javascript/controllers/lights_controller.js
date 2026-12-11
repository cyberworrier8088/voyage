import { Controller } from "@hotwired/stimulus"
import { SIZES, start, apply, allLit } from "arcade/lights"

const ARROWS = { ArrowLeft: [0, -1], ArrowRight: [0, 1], ArrowUp: [-1, 0], ArrowDown: [1, 0] }

export default class extends Controller {
  connect() {
    this.element.addEventListener("click", this.click)
    this.element.addEventListener("keydown", this.keydown)
  }

  disconnect() {
    this.element.removeEventListener("click", this.click)
    this.element.removeEventListener("keydown", this.keydown)
    this.element.replaceChildren()
  }

  mount({ seed, variant, state }) {
    this.paused = false
    this.state = state && SIZES[state.variant] ? state : start(seed, { variant: SIZES[variant] ? variant : "small" })
    this.current = [0, 0]
    this.render()
  }

  pause() {
    this.paused = true
  }

  resume() {
    this.paused = false
  }

  click = (event) => {
    const size = event.target.closest("[data-size]")
    if (size) return this.choose(size.dataset.size)
    const lantern = event.target.closest(".lights__lantern")
    if (lantern) this.tap(Number(lantern.dataset.row), Number(lantern.dataset.col))
  }

  keydown = (event) => {
    if (!this.state) return
    const onBoard = event.target === this.element
    if (onBoard && (ARROWS[event.key] || event.key === "Enter")) {
      event.preventDefault()
      return this.focusLantern()
    }
    if (!ARROWS[event.key] || !event.target.closest(".lights__lantern")) return
    event.preventDefault()
    this.move(...ARROWS[event.key])
  }

  choose(variant) {
    if (variant === this.state?.variant) return
    this.dispatch("restart", { prefix: "arcade", detail: { variant } })
  }

  tap(row, col) {
    if (this.paused || allLit(this.state.lit)) return
    this.state = apply(this.state, [row, col])
    this.current = [row, col]
    this.update()
    this.dispatch("change", { prefix: "arcade", detail: { state: this.state } })
    if (allLit(this.state.lit)) {
      const moves = this.state.moves
      this.dispatch("finished", { prefix: "arcade", detail: { moves, score: moves.length, won: true } })
    }
  }

  // Up and down go to the lantern in the next row that sits closest below or above, since rows are centred.
  move(dRow, dCol) {
    const { rows } = SIZES[this.state.variant]
    let [row, col] = this.current
    if (dRow) {
      const next = row + dRow
      if (next < 0 || next >= rows.length) return
      col = Math.round(col - (rows[row] - 1) / 2 + (rows[next] - 1) / 2)
      row = next
    } else {
      col += dCol
    }
    this.current = [row, Math.min(Math.max(col, 0), rows[row] - 1)]
    this.focusLantern()
  }

  focusLantern() {
    const [row, col] = this.current
    this.lanterns.forEach((lantern) => {
      lantern.tabIndex = Number(lantern.dataset.row) === row && Number(lantern.dataset.col) === col ? 0 : -1
    })
    this.lantern(row, col)?.focus({ preventScroll: true })
  }

  lantern(row, col) {
    return this.element.querySelector(`.lights__lantern[data-row="${row}"][data-col="${col}"]`)
  }

  render() {
    const { variant, par } = this.state
    const root = this.build("div", "lights")

    const bar = this.build("div", "lights__bar")
    const sizes = this.build("div", "tabs lights__sizes")
    sizes.setAttribute("role", "group")
    sizes.setAttribute("aria-label", "Board size")
    for (const size of Object.keys(SIZES)) {
      const key = this.build("button", "tab", size[0].toUpperCase() + size.slice(1))
      key.type = "button"
      key.dataset.size = size
      key.setAttribute("aria-pressed", String(size === variant))
      key.classList.toggle("is-current", size === variant)
      sizes.append(key)
    }
    const counts = this.build("dl", "lights__counts")
    this.taps = this.build("dd", "tally")
    counts.append(this.count("Taps", this.taps), this.count("Par", this.build("dd", "tally", String(par))))
    bar.append(sizes, counts)

    const grid = this.build("div", "lights__grid")
    grid.style.setProperty("--lights-rows", SIZES[variant].rows.length)
    grid.style.setProperty("--lights-widest", Math.max(...SIZES[variant].rows))
    SIZES[variant].rows.forEach((length, row) => {
      const line = this.build("div", "lights__row")
      for (let col = 0; col < length; col++) {
        const lantern = this.build("button", "lights__lantern")
        lantern.type = "button"
        lantern.dataset.row = row
        lantern.dataset.col = col
        lantern.append(this.build("span", "lights__sigil"))
        line.append(lantern)
      }
      grid.append(line)
    })

    this.result = this.build("p", "lights__result")
    this.result.setAttribute("role", "status")
    root.append(bar, grid, this.result)
    this.element.replaceChildren(root)
    this.lanterns = [...grid.querySelectorAll(".lights__lantern")]
    this.update()
  }

  update() {
    const { lit, moves } = this.state
    const [row, col] = this.current
    this.lanterns.forEach((lantern) => {
      const r = Number(lantern.dataset.row)
      const c = Number(lantern.dataset.col)
      lantern.classList.toggle("is-lit", lit[r][c])
      lantern.tabIndex = r === row && c === col ? 0 : -1
      lantern.setAttribute("aria-label", `Row ${r + 1}, lantern ${c + 1}, ${lit[r][c] ? "lit" : "dark"}`)
    })
    this.taps.textContent = String(moves.length)
    this.result.textContent = allLit(lit) ? `Lit in ${moves.length} ${moves.length === 1 ? "tap" : "taps"}.` : ""
  }

  count(label, value) {
    const row = this.build("div")
    row.append(this.build("dt", null, label), value)
    return row
  }

  build(tag, className, text) {
    const node = document.createElement(tag)
    if (className) node.className = className
    if (text != null) node.textContent = text
    return node
  }
}
