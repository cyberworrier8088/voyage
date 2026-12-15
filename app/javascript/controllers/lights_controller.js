import { Controller } from "@hotwired/stimulus"
import { SIZES, neighbours, start, apply, allLit, finished } from "arcade/lights"

const ARROWS = { ArrowLeft: [0, -1], ArrowRight: [0, 1], ArrowUp: [-1, 0], ArrowDown: [1, 0] }

export default class extends Controller {
  connect() {
    this.element.addEventListener("click", this.click)
    this.element.addEventListener("keydown", this.keydown)
    for (const type of ["pointerover", "pointerout", "focusin", "focusout"]) this.element.addEventListener(type, this.outline)
  }

  disconnect() {
    this.element.removeEventListener("click", this.click)
    this.element.removeEventListener("keydown", this.keydown)
    for (const type of ["pointerover", "pointerout", "focusin", "focusout"]) this.element.removeEventListener(type, this.outline)
    this.element.replaceChildren()
  }

  mount({ record, variant }) {
    this.paused = false
    this.hovered = null
    this.state = start(record.board, SIZES[variant] ? variant : "small")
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
    const lantern = event.target.closest(".lights__lantern")
    if (lantern) this.tap(Number(lantern.dataset.row), Number(lantern.dataset.col))
  }

  // Outlines the lanterns a tap would flip, for a mouse over a lantern or keyboard focus on one.
  outline = (event) => {
    if (!this.state || (event.pointerType && event.pointerType !== "mouse")) return
    if (event.type === "pointerover") this.hovered = event.target.closest(".lights__lantern")
    if (event.type === "pointerout") this.hovered = null
    this.showTargets()
  }

  showTargets() {
    const lantern = finished(this.state.lit) ? null : this.hovered || this.element.querySelector(".lights__lantern:focus-visible")
    const cells = lantern ? neighbours(SIZES[this.state.variant].rows, Number(lantern.dataset.row), Number(lantern.dataset.col)) : []
    this.lanterns.forEach((other) => {
      const row = Number(other.dataset.row)
      const col = Number(other.dataset.col)
      other.classList.toggle("is-target", cells.some(([r, c]) => r === row && c === col))
    })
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

  tap(row, col) {
    if (this.paused || finished(this.state.lit)) return
    const before = this.state.lit
    this.state = apply(this.state, [row, col])
    this.current = [row, col]
    this.update()
    this.lanterns.forEach((lantern) => {
      const r = Number(lantern.dataset.row)
      const c = Number(lantern.dataset.col)
      if (before[r][c] === this.state.lit[r][c]) return
      lantern.dataset.flip = this.state.lit[r][c] ? "on" : "off"
      lantern.style.setProperty("--lights-delay", r === row && c === col ? "0ms" : "60ms")
    })
    this.dispatch("change", { prefix: "arcade" })
    this.showTargets()
    if (finished(this.state.lit)) {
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
    const { variant, par, darkPar } = this.state
    const root = this.build("div", "lights")

    const counts = this.build("dl", "lights__counts")
    this.taps = this.build("dd", "tally")
    counts.append(this.count("Taps", this.taps), this.count("Lit par", this.build("dd", "tally", String(par))),
                  this.count("Dark par", this.build("dd", "tally", String(darkPar))))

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
    root.append(counts, grid, this.result)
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
    const taps = `${moves.length} ${moves.length === 1 ? "tap" : "taps"}`
    this.result.textContent = finished(lit) ? `${allLit(lit) ? "Lit" : "Dark"} in ${taps}.` : ""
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
