import { Controller } from "@hotwired/stimulus"
import { reducedMotion } from "settings"

// The Fairgrounds panel and the shell every game runs in.
//
// A game is a Stimulus controller in controllers/<game>_controller.js. Its identifier is the board's
// data-game-controller, and the board is the [data-game] element in home/_arcade. Opening a tile
// adds that identifier to the board's data-controller; going back removes it, so disconnect() must
// stop every timer and listener. The shell calls:
//   mount({ record, variant, state, step, reducedMotion })
//       start or continue a run from the server's record (ArcadePlay#record), or from a state the game
//       dispatched before; called again on the same instance for each new run, and when the board has
//       to be rebuilt from the server
//   pause() / resume()
// step(moves, tick) sends moves to the server and resolves to the draws it made for them, or to null
// when it failed. Games whose moves need new draws send every move this way (Arcade::GAMES steps).
// The game dispatches, from its element, with the "arcade" prefix:
//   arcade:change    { state }                 optional, after each move; any JSON value, kept for Resume
//   arcade:finished  { moves, score, won }     once per run, matching POST /arcade/finish
// Game keys only apply while the board has focus. Escape belongs to the shell.
const RUN_TTL_MS = 2 * 60 * 60 * 1000 - 60 * 1000
const MOUNT_TIMEOUT_MS = 10000
const FOCUS_TIMEOUT_MS = 3000
const STACKED = window.matchMedia("(width < 64rem)")
const STORAGE_PREFIX = "arcade:"
const UNPAID = "Daily limit for this game reached, no shells"

export default class extends Controller {
  static targets = ["panel", "list", "tile", "game", "stage", "board", "resume", "restart", "toast"]
  static values = { startUrl: String, runUrl: String, stepUrl: String, finishUrl: String }

  connect() {
    this.view = "list"
    document.addEventListener("visibilitychange", this.visibility)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.visibility)
    this.close()
  }

  depth({ detail: { region } }) {
    if (region !== "arcade") this.close()
  }

  async open({ params: { game } }) {
    if (this.view !== "list") return
    const opening = (this.opening = Symbol(game))
    this.show(game)
    const board = this.boardFor(game)
    board.hidden = false
    this.stageTarget.hidden = false
    this.focusWhenShown(board, opening)

    const saved = this.saved(game)
    const variant = board.dataset.variant
    const [controller, run] = await Promise.all([this.attach(board), saved ? this.reload(saved, variant) : this.begin(game, variant)])
    if (opening !== this.opening) return
    this.game = controller
    if (run?.resumed) {
      this.run = run
      this.showVariant(run)
      this.steps = Promise.resolve()
      this.waiting = true
      this.offerResume(game, true)
      this.game?.mount(this.mountOptions(run))
      this.game?.pause()
    } else if (run) {
      this.launch(run)
    }
  }

  // A saved run is rebuilt from the server's record, since a step's reply may have been lost.
  async reload(saved, variant) {
    const synced = await this.fetchRecord(saved)
    if (synced) return synced
    this.forget(saved.game)
    return this.begin(saved.game, variant)
  }

  async fetchRecord(run) {
    const response = await this.get(`${this.runUrlValue}?run_id=${encodeURIComponent(run.id)}`)
    if (!response?.ok) return null
    const record = await response.json()
    return { ...run, record, step: record.step ?? 0, resumed: true }
  }

  back(event) {
    event?.preventDefault()
    this.close({ focus: true })
  }

  escape(event) {
    if (this.view === "list" || this.element.dataset.exploreRegion !== "arcade") return
    if (event.target.closest?.("input, textarea, select, [contenteditable]") || document.querySelector("dialog[open]")) return
    event.stopPropagation()
    this.close({ focus: true })
  }

  resume() {
    if (!this.waiting) return
    this.waiting = false
    this.offerResume(this.view, false)
    this.game?.resume()
    this.boardFor(this.view).focus({ preventScroll: true })
  }

  resize({ params: { variant } }) {
    const board = this.boardFor(this.view)
    if (!board || variant === this.run?.variant) return
    board.dataset.variant = variant
    this.restart()
  }

  async restart() {
    const game = this.view
    if (game === "list") return
    const board = this.boardFor(game)
    const opening = (this.opening = Symbol(game))
    this.game?.pause()
    this.forget(game)
    this.run = null
    this.waiting = false
    this.offerResume(game, false)
    board.focus({ preventScroll: true })
    const run = await this.begin(game, board.dataset.variant)
    if (run && opening === this.opening) this.launch(run)
  }

  change({ detail }) {
    if (!this.run || this.run.result) return
    this.run.state = detail?.state ?? null
    this.store(this.run)
  }

  // Each step waits for the one before, so the server gets them in order.
  step = (moves, tick = null) => {
    const run = this.run
    const reply = this.steps.then(() => this.sendStep(run, moves, tick))
    this.steps = reply.catch(() => null)
    return reply
  }

  async sendStep(run, moves, tick) {
    if (!run || run !== this.run) return null
    const index = run.step + 1
    const body = JSON.stringify({ run_id: run.id, index, moves, tick })
    let response = await this.post(this.stepUrlValue, body)
    if (response === null || response.status >= 500) response = await this.post(this.stepUrlValue, body)
    if (run !== this.run) return null
    if (response?.status === 409) {
      this.resync(run)
      return null
    }
    if (!response?.ok) {
      this.toast("Not saved")
      return null
    }
    run.step = index
    return (await response.json()).draws
  }

  // The server has a different run than the board shows, so the board is rebuilt from the server's record.
  async resync(run) {
    const synced = await this.fetchRecord(run)
    if (run !== this.run || !synced) return
    this.run = synced
    this.game?.mount(this.mountOptions(synced))
  }

  async finished({ detail }) {
    const run = this.run
    if (!run || run.result) return
    run.result = { moves: detail.moves, score: detail.score, won: detail.won }
    this.forget(run.game)
    await this.steps
    const body = JSON.stringify({ run_id: run.id, ...run.result })
    let response = await this.post(this.finishUrlValue, body)
    if (response === null || response.status >= 500) {
      response = await this.post(this.finishUrlValue, body)
      // A 409 here means the first attempt was saved and only its reply was lost.
      if (response?.status === 409) return
    }
    if (!response?.ok) return this.toast("Not saved")

    const { best, shells, shells_left_this_week: left } = await response.json()
    if (best) this.showBest(run.game, run.variant, best.score)
    if (shells > 0) this.toast(`+${shells} silver ${shells === 1 ? "shell" : "shells"}`, "success")
    else if (left === 0) this.toast("Weekly shell limit reached", "info")
  }

  visibility = () => {
    if (this.view === "list" || this.waiting) return
    document.hidden ? this.game?.pause() : this.game?.resume()
  }

  close({ focus = false } = {}) {
    const game = this.view
    if (!game || game === "list") return
    this.opening = null
    this.game?.pause()
    this.detach(this.boardFor(game))
    this.stageTarget.hidden = true
    this.game = null
    this.run = null
    this.waiting = false
    this.show("list")
    if (focus) this.tileFor(game)?.focus({ preventScroll: true })
  }

  show(view) {
    this.view = view
    this.listTarget.hidden = view !== "list"
    this.gameTargets.forEach((section) => { section.hidden = section.dataset.game !== view })
    this.panelTarget.classList.toggle("is-playing", view !== "list")
    this.boardTargets.forEach((board) => { if (board.dataset.game !== view) board.hidden = true })
  }

  // The panel can still be hidden while the map zooms, and a hidden board can't take focus.
  // Below 64rem the panel sits under the map, so the game's heading and board are scrolled into view.
  focusWhenShown(board, opening) {
    const deadline = performance.now() + FOCUS_TIMEOUT_MS
    const attempt = () => {
      if (opening !== this.opening || board.hidden) return
      if (board.checkVisibility()) {
        if (STACKED.matches) this.gameTargets.find((section) => !section.hidden)?.scrollIntoView({ block: "start" })
        return board.focus({ preventScroll: true })
      }
      if (performance.now() < deadline) requestAnimationFrame(attempt)
    }
    attempt()
  }

  offerResume(game, offered) {
    const section = this.sectionFor(game)
    const resume = this.resumeTargets.find((key) => section.contains(key))
    const restart = this.restartTargets.find((key) => section.contains(key))
    resume.hidden = !offered
    restart.classList.toggle("key--primary", !offered)
    restart.classList.toggle("key--secondary", offered)
  }

  launch(run) {
    this.run = { ...run, startedAt: Date.now(), state: null }
    this.showVariant(run)
    this.steps = Promise.resolve()
    this.store(this.run)
    this.game?.mount(this.mountOptions(this.run))
    if (run.paid === false) this.toast(UNPAID, "info")
  }

  showVariant({ game, variant }) {
    if (!variant) return
    this.boardFor(game).dataset.variant = variant
    this.sectionFor(game).querySelectorAll(".arcade__sizes .tab").forEach((size) => {
      const current = size.dataset.variant === variant
      size.setAttribute("aria-pressed", String(current))
      size.classList.toggle("is-current", current)
    })
  }

  mountOptions({ record, variant, state }) {
    return { record, variant: variant || null, state: state ?? null, reducedMotion: reducedMotion(), step: this.step }
  }

  async begin(game, variant) {
    const response = await this.post(this.startUrlValue, JSON.stringify(variant ? { game, variant } : { game }))
    if (!response?.ok) {
      this.toast("Not started")
      return null
    }
    const { run_id: id, paid, ...record } = await response.json()
    return { game, variant: variant || null, id, record, step: 0, paid }
  }

  // Controllers load when their identifier first appears in data-controller, so the instance is polled for.
  async attach(board) {
    const identifier = board.dataset.gameController
    const names = (board.dataset.controller || "").split(/\s+/).filter(Boolean)
    if (!names.includes(identifier)) board.dataset.controller = [...names, identifier].join(" ")
    const deadline = performance.now() + MOUNT_TIMEOUT_MS
    while (performance.now() < deadline && !board.hidden) {
      const controller = this.application.getControllerForElementAndIdentifier(board, identifier)
      if (controller) return controller
      await new Promise((resolve) => setTimeout(resolve, 50))
    }
    return null
  }

  detach(board) {
    const names = (board.dataset.controller || "").split(/\s+/).filter((name) => name && name !== board.dataset.gameController)
    names.length ? (board.dataset.controller = names.join(" ")) : board.removeAttribute("data-controller")
    board.hidden = true
  }

  showBest(game, variant, score) {
    const section = this.sectionFor(game)
    const unit = score === 1 ? section.dataset.unit : section.dataset.units
    const text = [score.toLocaleString("en-US"), unit].filter(Boolean).join(" ")
    const record = section.querySelector(`[data-variant="${variant || ""}"]`)
    if (record) {
      record.querySelector("[data-field=best]").textContent = text
      record.hidden = false
    }

    const tile = this.tileFor(game)
    if (!tile.dataset.variant || tile.dataset.variant === (variant || "")) {
      tile.dataset.variant = variant || ""
      tile.querySelector("[data-field=best]").textContent = `Best ${text}`
    }
  }

  async get(url) {
    try {
      return await fetch(url, { headers: { Accept: "application/json" } })
    } catch {
      return null
    }
  }

  async post(url, body) {
    try {
      return await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json",
                   "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body
      })
    } catch {
      return null
    }
  }

  toast(message, tone = "alert") {
    const template = this.toastTargets.find((target) => target.dataset.tone === tone)
    const toast = template.content.firstElementChild.cloneNode(true)
    toast.querySelector(".toast__text").textContent = message
    let stack = document.querySelector(".toast-stack")
    if (!stack) {
      stack = Object.assign(document.createElement("div"), { className: "toast-stack" })
      stack.setAttribute("role", "status")
      stack.setAttribute("aria-live", "polite")
      document.body.append(stack)
    }
    stack.append(toast)
  }

  saved(game) {
    try {
      const run = JSON.parse(sessionStorage.getItem(STORAGE_PREFIX + game))
      if (run?.id && Date.now() - run.startedAt < RUN_TTL_MS) return run
    } catch {
      return null
    }
    this.forget(game)
    return null
  }

  // The record stays on the server. Only the run's id, and a game's own state, are kept here.
  store({ game, variant, id, startedAt, state }) {
    try {
      sessionStorage.setItem(STORAGE_PREFIX + game, JSON.stringify({ game, variant, id, startedAt, state }))
    } catch {
    }
  }

  forget(game) {
    try {
      sessionStorage.removeItem(STORAGE_PREFIX + game)
    } catch {
    }
  }

  boardFor(game) {
    return this.boardTargets.find((board) => board.dataset.game === game)
  }

  sectionFor(game) {
    return this.gameTargets.find((section) => section.dataset.game === game)
  }

  tileFor(game) {
    return this.tileTargets.find((tile) => tile.dataset.game === game)
  }
}
