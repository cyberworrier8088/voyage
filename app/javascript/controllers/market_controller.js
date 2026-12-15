import { Controller } from "@hotwired/stimulus"
import { replay, supply, accepts, apply, neighbours, target, SIZE, CELLS } from "arcade/market"

const KINDS = ["Quicksand Island", "Mount Blair", "Merino Fields", "Pyrospokes", "Ferris City"]
const CLEAR_MS = 160
const FALL_MS = 260
const NUDGE_MS = 120
const MAX_NOTCHES = 20
const ARROWS = { ArrowLeft: [0, -1], ArrowRight: [0, 1], ArrowUp: [-1, 0], ArrowDown: [1, 0] }

// Market Swap, the match-3 game in the Fairgrounds shell (see arcade_controller.js).
export default class extends Controller {
  connect() {
    this.timers = []
    this.element.addEventListener("keydown", this.key)
    this.element.addEventListener("pointerdown", this.press)
  }

  disconnect() {
    this.stop()
    this.release?.()
    this.element.removeEventListener("keydown", this.key)
    this.element.removeEventListener("pointerdown", this.press)
    this.element.removeAttribute("aria-activedescendant")
    this.element.replaceChildren()
    this.grid = null
    this.state = null
  }

  mount({ record, step, reducedMotion }) {
    this.stop()
    this.build()
    this.reducedMotion = reducedMotion
    this.paused = false
    this.step = step
    this.run = Symbol("run")
    this.state = replay(record)
    this.cursor = Math.floor(CELLS / 2)
    this.selected = null
    this.drag = null
    this.draw(this.state.board)
    this.update(this.state)
    this.line.textContent = this.result(this.state)
  }

  pause() {
    this.paused = true
    this.drag = null
    this.settle()
  }

  resume() {
    this.paused = false
  }

  build() {
    if (this.grid) return
    const market = document.createElement("div")
    market.className = "market"
    market.innerHTML = `
      <div class="market__hud">
        <div class="market__stat"><span>Score</span><b class="tally" data-field="score">0</b></div>
        <div class="market__goal">
          <span data-field="target"></span>
          <div class="meter meter--gold" role="meter" aria-valuemin="0"><span class="meter__fill"></span></div>
        </div>
        <div class="market__stat"><span>Moves</span><b class="tally" data-field="moves">0</b></div>
      </div>
      <div class="market__grid"></div>
      <p class="market__line" aria-live="polite"></p>`
    this.grid = market.querySelector(".market__grid")
    this.tiles = Array.from({ length: CELLS }, (_, cell) => {
      const tile = document.createElement("button")
      tile.type = "button"
      tile.tabIndex = -1
      tile.className = "market__tile"
      tile.id = `market-tile-${cell}`
      tile.dataset.cell = cell
      tile.innerHTML = `<span class="sigil" aria-hidden="true"></span>`
      return tile
    })
    this.grid.append(...this.tiles)
    this.meter = market.querySelector(".meter")
    this.fields = Object.fromEntries([...market.querySelectorAll("[data-field]")].map((el) => [el.dataset.field, el]))
    this.line = market.querySelector(".market__line")
    this.element.replaceChildren(market)
  }

  draw(board) {
    board.forEach((kind, cell) => {
      const tile = this.tiles[cell]
      tile.dataset.kind = kind
      tile.classList.remove("is-clearing", "is-falling", "is-nudged")
      tile.style.removeProperty("--fall")
    })
    this.mark()
  }

  mark() {
    this.tiles.forEach((tile, cell) => {
      const row = Math.floor(cell / SIZE) + 1, col = (cell % SIZE) + 1
      const selected = cell === this.selected
      tile.classList.toggle("is-cursor", cell === this.cursor)
      tile.classList.toggle("is-selected", selected)
      tile.setAttribute("aria-pressed", selected)
      tile.setAttribute("aria-label", `${KINDS[tile.dataset.kind] ?? ""}, row ${row}, column ${col}`)
    })
    this.element.setAttribute("aria-activedescendant", this.tiles[this.cursor].id)
  }

  update({ score, stall, stallScore, movesLeft }) {
    const goal = target(stall)
    this.fields.score.textContent = score.toLocaleString("en-US")
    this.fields.moves.textContent = movesLeft
    this.fields.target.textContent = `Target ${goal.toLocaleString("en-US")}`
    const notches = (goal <= MAX_NOTCHES ? goal : null) ??
      [...Array(MAX_NOTCHES - 1).keys()].map((n) => MAX_NOTCHES - n).find((n) => goal % n === 0) ?? 10
    this.meter.style.setProperty("--meter-step", `${100 / notches}%`)
    this.meter.style.setProperty("--meter-fill", Math.min(stallScore / goal, 1))
    this.meter.setAttribute("aria-valuenow", Math.min(stallScore, goal))
    this.meter.setAttribute("aria-valuemax", goal)
    this.meter.setAttribute("aria-valuetext", `${stallScore} of ${goal}`)
    this.meter.setAttribute("aria-label", this.fields.target.textContent)
  }

  result(state) {
    if (state.over) return `Out of moves at ${state.score.toLocaleString("en-US")}.`
    if (state.cleared) return `Scored ${state.cleared.score.toLocaleString("en-US")} in ${state.cleared.moves} moves.`
    return ""
  }

  key = (event) => {
    if (event.target !== this.element || !this.state || event.altKey || event.ctrlKey || event.metaKey) return
    const arrow = ARROWS[event.key]
    if (arrow) {
      event.preventDefault()
      const row = Math.floor(this.cursor / SIZE) + arrow[0], col = (this.cursor % SIZE) + arrow[1]
      if (row < 0 || row >= SIZE || col < 0 || col >= SIZE) return
      this.cursor = row * SIZE + col
      this.mark()
    } else if (event.key === "Enter" || event.key === " ") {
      event.preventDefault()
      this.pick(this.cursor)
    }
  }

  press = (event) => {
    const tile = event.target.closest?.(".market__tile")
    if (!tile || !this.state || event.button > 0) return
    event.preventDefault()
    event.stopPropagation()
    this.element.focus({ preventScroll: true })
    const cell = Number(tile.dataset.cell)
    this.drag = { cell, x: event.clientX, y: event.clientY, id: event.pointerId }
    const move = (e) => {
      if (!this.drag || e.pointerId !== this.drag.id) return
      const dx = e.clientX - this.drag.x, dy = e.clientY - this.drag.y
      if (Math.max(Math.abs(dx), Math.abs(dy)) < tile.offsetWidth / 2) return
      const to = Math.abs(dx) > Math.abs(dy) ? cell + Math.sign(dx) : cell + Math.sign(dy) * SIZE
      this.drag = null
      if (neighbours(cell, to)) {
        this.selected = null
        this.cursor = to
        this.swap(cell, to)
      }
    }
    const up = (e) => {
      if (this.drag && e.pointerId === this.drag.id) {
        this.drag = null
        this.pick(cell)
      }
      this.release()
    }
    this.release?.()
    this.release = () => {
      window.removeEventListener("pointermove", move)
      window.removeEventListener("pointerup", up)
      window.removeEventListener("pointercancel", up)
      this.release = null
    }
    window.addEventListener("pointermove", move)
    window.addEventListener("pointerup", up)
    window.addEventListener("pointercancel", up)
  }

  pick(cell) {
    if (this.paused || this.busy || this.state.over) return
    this.cursor = cell
    if (this.selected === null || (this.selected !== cell && !neighbours(this.selected, cell))) {
      this.selected = cell
    } else if (this.selected === cell) {
      this.selected = null
    } else {
      const from = this.selected
      this.selected = null
      this.swap(from, cell)
    }
    this.mark()
  }

  // The swap shows at once. The refills come from the server's draws, so the clears wait for its reply.
  async swap(from, to) {
    if (this.paused || this.busy || this.state.over) return
    const before = this.state
    if (!accepts(before, [from, to])) return this.nudge(from, to)

    const run = this.run
    this.busy = true
    this.line.textContent = ""
    this.mark()
    const swapped = before.board.slice()
    ;[swapped[from], swapped[to]] = [swapped[to], swapped[from]]
    this.draw(swapped)
    const draws = await this.step([[from, to]])
    if (run !== this.run) return
    if (!draws) return this.settle()

    const next = apply(supply(before, draws), [from, to])
    this.state = next
    if (next.over) this.dispatch("finished", { prefix: "arcade", detail: { moves: next.moves, score: next.score, won: next.stall > 0 } })
    if (this.paused) return this.settle()
    // The server refuses a run whose moves come faster than the animation allows, so the board shows the result
    // at once and stays busy as long.
    if (this.reducedMotion) {
      this.draw(next.board)
      this.update(next)
      return this.play([[CLEAR_MS + FALL_MS, () => {}]], () => this.settle())
    }

    let score = before.score
    const frames = next.steps.flatMap((step) => [
      [0, () => step.cleared.forEach((cell) => this.tiles[cell].classList.add("is-clearing"))],
      [CLEAR_MS, () => {
        score += step.gained
        this.fields.score.textContent = score.toLocaleString("en-US")
        this.fall(step)
      }],
      [FALL_MS, () => {}]
    ])
    this.play(frames, () => this.settle())
  }

  fall({ board, fall }) {
    this.draw(board)
    this.tiles.forEach((tile, cell) => {
      if (!fall[cell]) return
      tile.style.setProperty("--fall", fall[cell])
      tile.classList.add("is-falling")
    })
    this.grid.offsetWidth
    this.tiles.forEach((tile) => tile.classList.remove("is-falling"))
  }

  nudge(from, to) {
    this.mark()
    if (this.reducedMotion) return
    const dx = (to % SIZE) - (from % SIZE), dy = Math.floor(to / SIZE) - Math.floor(from / SIZE)
    ;[[from, 1], [to, -1]].forEach(([cell, sign]) => {
      const tile = this.tiles[cell]
      tile.style.setProperty("--dx", dx * sign)
      tile.style.setProperty("--dy", dy * sign)
      tile.classList.add("is-nudged")
    })
    this.play([[NUDGE_MS, () => [from, to].forEach((cell) => this.tiles[cell].classList.remove("is-nudged"))]])
  }

  play(frames, done) {
    let delay = 0
    frames.forEach(([wait, run]) => {
      delay += wait
      this.timers.push(setTimeout(run, delay))
    })
    if (done) this.timers.push(setTimeout(done, delay))
  }

  stop() {
    this.timers?.forEach(clearTimeout)
    this.timers = []
    this.busy = false
  }

  get busy() {
    return this.element.getAttribute("aria-busy") === "true"
  }

  set busy(busy) {
    busy ? this.element.setAttribute("aria-busy", "true") : this.element.removeAttribute("aria-busy")
  }

  settle() {
    this.stop()
    if (!this.state || !this.grid) return
    this.draw(this.state.board)
    this.update(this.state)
    this.line.textContent = this.result(this.state)
  }
}
