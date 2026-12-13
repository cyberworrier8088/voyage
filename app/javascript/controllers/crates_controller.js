import { Controller } from "@hotwired/stimulus"
import * as Crates from "arcade/crates"

// Held keys repeat every REPEAT_MS, and Arcade::Crates::MIN_MOVE_MS must stay below it.
const REPEAT_DELAY_MS = 170
const REPEAT_MS = 50
const MAX_FRAME_MS = 100
// ArcadePlay refuses more moves than this.
const MAX_MOVES = 10_000
const MAX_HELD = 64
const FLASH_MS = 160
const SIDE_REM = 4.5
const KEYMAP = { ArrowLeft: "left", ArrowRight: "right", ArrowDown: "down", ArrowUp: "turn", " ": "drop" }
const REPEATS = new Set(["left", "right", "down"])
const FILLS = ["sky-400", "grape-300", "grape-500", "blue-500", "green-500", "red-500", "gold-500", "wood-500", "ink-500"]
const MARKS = ["bar", "corner", "ring", "square", "plus", "dot", "cross", "triangle", "diamond"]
const TOUCH_KEYS = [
  ["left", "Left", "M15 6l-6 6 6 6"],
  ["turn", "Turn", "M20 12a8 8 0 1 1-2.34-5.66M20 4v5h-5"],
  ["right", "Right", "M9 6l6 6-6 6"],
  ["drop", "Drop", "M12 4v15M6 13l6 6 6-6"]
]

export default class extends Controller {
  connect() {
    this.build()
    this.running = false
    this.readColours()
    this.element.addEventListener("keydown", this.keydown)
    this.element.addEventListener("keyup", this.keyup)
    this.element.addEventListener("focusout", this.stopRepeat)
    this.resizer = new ResizeObserver(() => this.resize())
    this.resizer.observe(this.element)
    this.themeObserver = new MutationObserver(this.themeChanged)
    this.themeObserver.observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] })
    this.scheme = window.matchMedia("(prefers-color-scheme: dark)")
    this.scheme.addEventListener("change", this.themeChanged)
  }

  disconnect() {
    this.pause()
    cancelAnimationFrame(this.flashFrame)
    this.flashFrame = null
    this.element.removeEventListener("keydown", this.keydown)
    this.element.removeEventListener("keyup", this.keyup)
    this.element.removeEventListener("focusout", this.stopRepeat)
    this.resizer.disconnect()
    this.themeObserver.disconnect()
    this.scheme.removeEventListener("change", this.themeChanged)
    this.element.replaceChildren()
  }

  mount({ record, step, reducedMotion }) {
    this.pause()
    this.reducedMotion = reducedMotion
    this.flash = null
    this.finished = false
    this.step = step
    this.run = Symbol("run")
    this.game = Crates.replay(record)
    this.moves = record.moves.slice()
    this.clock = this.game.tick * Crates.TICK_MS
    this.sent = { moves: this.moves.length, placed: this.game.placed }
    this.sending = false
    this.held = []
    this.end.hidden = true
    this.update()
    if (this.game.over) this.finish()
    else this.resume()
  }

  pause() {
    this.running = false
    cancelAnimationFrame(this.frameId)
    this.stopRepeat()
  }

  resume() {
    if (!this.game || this.game.over || this.running) return
    this.running = true
    this.last = performance.now()
    this.frameId = requestAnimationFrame(this.frame)
  }

  frame = (now) => {
    if (!this.running) return
    // A frame's timestamp can be earlier than the performance.now() that resume() read.
    if (!this.game.waiting) this.clock += Math.min(Math.max(now - this.last, 0), MAX_FRAME_MS)
    this.last = now
    const before = this.game
    this.game = Crates.advance(before, this.tick())
    this.settle(before)
    if (this.running) this.frameId = requestAnimationFrame(this.frame)
  }

  // Keys pressed while the next crate is on its way are played once it arrives, at the tick it was dealt.
  input(key) {
    if (!this.running || this.game.over) return
    if (this.game.waiting) return this.queueKey(key)
    const before = this.game
    const advanced = Crates.advance(before, this.tick())
    if (advanced.waiting || advanced.over) {
      this.game = advanced
      if (advanced.waiting) this.queueKey(key)
      return this.settle(before)
    }
    const move = [this.tick(), key]
    this.game = Crates.apply(advanced, move)
    this.moves.push(move)
    if (this.moves.length >= MAX_MOVES) this.game = { ...this.game, over: true }
    this.settle(before)
  }

  queueKey(key) {
    if (this.held.length < MAX_HELD) this.held.push(key)
  }

  settle(before) {
    const game = this.game
    if (game.waiting) this.clock = game.tick * Crates.TICK_MS
    if (game.rows > before.rows && !this.reducedMotion) this.flash = { rows: game.cleared, at: performance.now() }
    this.sendStep()
    if (game.over) return this.finish()
    if (game !== before) this.update()
  }

  // Each lock deals a piece, so the moves up to it go to the server, which sends back the draws it made.
  async sendStep() {
    if (this.sending || this.game.placed === this.sent.placed) return
    const run = this.run
    const moves = this.moves.slice(this.sent.moves)
    this.sent = { moves: this.moves.length, placed: this.game.placed }
    this.sending = true
    const draws = await this.step(moves, this.game.tick)
    if (run !== this.run) return
    this.sending = false
    if (!draws) return this.pause()
    const before = this.game
    this.game = Crates.supply(before, draws)
    this.settle(before)
    while (this.held.length && !this.game.waiting && !this.game.over) this.input(this.held.shift())
  }

  // The run is reported once the server has the last lock's moves. Until then sendStep calls back here.
  finish() {
    if (this.finished) return
    this.pause()
    this.update()
    const rows = this.game.rows
    this.end.querySelector("[data-field=rows]").textContent = `Cleared ${rows} ${rows === 1 ? "row" : "rows"}.`
    this.end.hidden = false
    if (this.sending) return
    this.finished = true
    this.dispatch("finished", { prefix: "arcade", detail: { moves: this.moves, score: rows, won: false } })
  }

  tick() {
    return Math.floor(this.clock / Crates.TICK_MS)
  }

  keydown = (event) => {
    const key = KEYMAP[event.key]
    if (!key || event.altKey || event.ctrlKey || event.metaKey) return
    event.preventDefault()
    if (event.repeat) return
    this.press(key)
  }

  keyup = (event) => {
    if (KEYMAP[event.key] === this.repeating) this.stopRepeat()
  }

  press(key) {
    this.stopRepeat()
    this.input(key)
    if (!REPEATS.has(key)) return
    this.repeating = key
    this.repeatTimer = setTimeout(() => {
      this.repeatTimer = setInterval(() => this.input(key), REPEAT_MS)
    }, REPEAT_DELAY_MS)
  }

  stopRepeat = () => {
    clearTimeout(this.repeatTimer)
    clearInterval(this.repeatTimer)
    this.repeating = null
  }

  touch = (event) => {
    event.preventDefault()
    this.element.focus({ preventScroll: true })
    const button = event.currentTarget
    button.classList.add("is-pressed")
    button.setPointerCapture?.(event.pointerId)
    this.press(button.dataset.key)
  }

  release = (event) => {
    event.currentTarget.classList.remove("is-pressed")
    this.stopRepeat()
  }

  themeChanged = () => {
    this.readColours()
    this.update()
  }

  build() {
    const html = `
      <div class="crates__layout">
        <div class="crates__well">
          <canvas class="crates__hold" aria-hidden="true"></canvas>
          <div class="crates__end" role="status" hidden>
            <p class="crates__end-title">The hold's full.</p>
            <p data-field="rows"></p>
          </div>
        </div>
        <dl class="crates__side">
          <div><dt>Rows</dt><dd class="tally" data-field="rows"></dd></div>
          <div><dt>Speed</dt><dd class="tally" data-field="speed"></dd></div>
          <div><dt>Next</dt><dd><canvas class="crates__next" aria-hidden="true"></canvas></dd></div>
        </dl>
        <div class="crates__keys">
          ${TOUCH_KEYS.map(([key, label, path]) => `
            <button type="button" class="key crates__key" data-key="${key}" tabindex="-1" aria-label="${label}">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${path}"/></svg>
            </button>`).join("")}
        </div>
        <span class="crates__probe" hidden></span>
      </div>`
    this.element.innerHTML = html
    this.layout = this.element.querySelector(".crates__layout")
    this.hold = this.element.querySelector(".crates__hold")
    this.preview = this.element.querySelector(".crates__next")
    this.end = this.element.querySelector(".crates__end")
    this.rowsField = this.element.querySelector(".crates__side [data-field=rows]")
    this.speedField = this.element.querySelector("[data-field=speed]")
    this.keys = this.element.querySelector(".crates__keys")
    this.probe = this.element.querySelector(".crates__probe")
    this.keys.querySelectorAll("button").forEach((button) => {
      button.addEventListener("pointerdown", this.touch)
      button.addEventListener("pointerup", this.release)
      button.addEventListener("pointercancel", this.release)
    })
  }

  // Tokens use light-dark(), which only resolves on a real property, so each one is read through the probe.
  readColours() {
    const resolve = (token) => {
      this.probe.style.color = `var(--color-${token})`
      return getComputedStyle(this.probe).color
    }
    const ink = resolve("shade")
    const paper = resolve("cream")
    this.colours = {
      paper,
      fills: FILLS.map(resolve),
      marks: FILLS.map((token) => {
        const fill = luminance(resolve(token))
        return contrast(fill, luminance(ink)) > contrast(fill, luminance(paper)) ? ink : paper
      })
    }
  }

  resize() {
    const style = getComputedStyle(this.layout)
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize)
    const gap = parseFloat(style.columnGap) || 0
    const keys = this.keys.offsetHeight ? this.keys.offsetHeight + (parseFloat(style.rowGap) || 0) : 0
    const width = this.layout.clientWidth - SIDE_REM * rem - gap
    const height = this.layout.clientHeight - keys
    this.cell = Math.max(8, Math.floor(Math.min(width / Crates.WIDTH, height / Crates.HEIGHT)))
    this.layout.style.setProperty("--crates-cell", `${this.cell}px`)
    this.sizeCanvas(this.hold, this.cell * Crates.WIDTH, this.cell * Crates.HEIGHT)
    this.previewCell = Math.min(16, Math.floor((SIDE_REM * rem) / 4))
    this.sizeCanvas(this.preview, this.previewCell * 4, this.previewCell * 2)
    this.update()
  }

  sizeCanvas(canvas, width, height) {
    const ratio = window.devicePixelRatio || 1
    canvas.style.width = `${width}px`
    canvas.style.height = `${height}px`
    canvas.width = Math.round(width * ratio)
    canvas.height = Math.round(height * ratio)
    canvas.getContext("2d").setTransform(ratio, 0, 0, ratio, 0, 0)
  }

  update() {
    if (!this.cell || !this.colours) return
    const game = this.game
    this.rowsField.textContent = game ? game.rows : 0
    this.speedField.textContent = Crates.speed(game ? game.rows : 0)
    this.drawHold(game)
    this.drawNext(game)
    if (this.flash && !this.flashFrame) this.flashFrame = requestAnimationFrame(this.fade)
  }

  fade = () => {
    this.flashFrame = null
    if (!this.flash) return
    if (performance.now() - this.flash.at >= FLASH_MS) this.flash = null
    this.drawHold(this.game)
    if (this.flash) this.flashFrame = requestAnimationFrame(this.fade)
  }

  drawHold(game) {
    const ctx = this.hold.getContext("2d")
    const size = this.cell
    ctx.clearRect(0, 0, size * Crates.WIDTH, size * Crates.HEIGHT)
    ctx.globalAlpha = 0.06
    ctx.fillStyle = this.colours.paper
    for (let row = 0; row < Crates.HEIGHT; row++) {
      for (let col = 0; col < Crates.WIDTH; col++) roundRect(ctx, col * size + 1, row * size + 1, size - 2, size - 2, size * 0.18).fill()
    }
    ctx.globalAlpha = 1
    if (!game) return

    game.cells.forEach((value, index) => {
      if (value) this.drawCell(ctx, index % Crates.WIDTH, Math.floor(index / Crates.WIDTH), value - 1, size)
    })
    if (game.piece && !game.over) {
      const guide = Crates.landing(game)
      if (guide.y !== game.piece.y) {
        ctx.strokeStyle = this.colours.fills[guide.kind]
        ctx.lineWidth = Math.max(2, size * 0.1)
        for (const [col, row] of Crates.cellsOf(guide)) {
          const inset = ctx.lineWidth / 2 + 1
          roundRect(ctx, col * size + inset, row * size + inset, size - inset * 2, size - inset * 2, size * 0.16).stroke()
        }
      }
      for (const [col, row] of Crates.cellsOf(game.piece)) this.drawCell(ctx, col, row, game.piece.kind, size)
    }
    if (this.flash) {
      ctx.globalAlpha = 0.8 * (1 - (performance.now() - this.flash.at) / FLASH_MS)
      ctx.fillStyle = this.colours.paper
      for (const row of this.flash.rows) ctx.fillRect(0, row * size, size * Crates.WIDTH, size)
      ctx.globalAlpha = 1
    }
  }

  drawNext(game) {
    const ctx = this.preview.getContext("2d")
    const size = this.previewCell
    ctx.clearRect(0, 0, size * 4, size * 2)
    if (!game || game.next === null) return
    const cells = Crates.shape(game.next, 0)
    const xs = cells.map(([x]) => x), ys = cells.map(([, y]) => y)
    const left = (4 - (Math.max(...xs) - Math.min(...xs) + 1)) / 2 - Math.min(...xs)
    const top = (2 - (Math.max(...ys) - Math.min(...ys) + 1)) / 2 - Math.min(...ys)
    for (const [x, y] of cells) this.drawCell(ctx, x + left, y + top, game.next, size)
  }

  drawCell(ctx, col, row, kind, size) {
    const x = col * size, y = row * size
    ctx.fillStyle = this.colours.fills[kind]
    roundRect(ctx, x + 1, y + 1, size - 2, size - 2, size * 0.18).fill()

    const mark = this.colours.marks[kind]
    const cx = x + size / 2, cy = y + size / 2, r = size * 0.2
    ctx.fillStyle = mark
    ctx.strokeStyle = mark
    ctx.lineWidth = Math.max(1.5, size * 0.09)
    ctx.lineCap = "round"
    ctx.beginPath()
    switch (MARKS[kind]) {
      case "bar": ctx.moveTo(cx - r, cy); ctx.lineTo(cx + r, cy); ctx.stroke(); break
      case "corner": ctx.moveTo(cx - r, cy - r); ctx.lineTo(cx - r, cy + r); ctx.lineTo(cx + r, cy + r); ctx.stroke(); break
      case "ring": ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.stroke(); break
      case "square": ctx.rect(cx - r * 0.8, cy - r * 0.8, r * 1.6, r * 1.6); ctx.fill(); break
      case "plus": ctx.moveTo(cx - r, cy); ctx.lineTo(cx + r, cy); ctx.moveTo(cx, cy - r); ctx.lineTo(cx, cy + r); ctx.stroke(); break
      case "dot": ctx.arc(cx, cy, r * 0.6, 0, Math.PI * 2); ctx.fill(); break
      case "cross": ctx.moveTo(cx - r, cy - r); ctx.lineTo(cx + r, cy + r); ctx.moveTo(cx + r, cy - r); ctx.lineTo(cx - r, cy + r); ctx.stroke(); break
      case "triangle": ctx.moveTo(cx, cy - r); ctx.lineTo(cx + r, cy + r * 0.8); ctx.lineTo(cx - r, cy + r * 0.8); ctx.closePath(); ctx.fill(); break
      case "diamond": ctx.moveTo(cx, cy - r); ctx.lineTo(cx + r, cy); ctx.lineTo(cx, cy + r); ctx.lineTo(cx - r, cy); ctx.closePath(); ctx.fill(); break
    }
  }
}

function roundRect(ctx, x, y, width, height, radius) {
  ctx.beginPath()
  ctx.roundRect(x, y, width, height, radius)
  return ctx
}

function luminance(colour) {
  const [r, g, b] = colour.match(/[\d.]+/g).slice(0, 3).map((value) => {
    const c = Number(value) / 255
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
  })
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

function contrast(a, b) {
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
}
