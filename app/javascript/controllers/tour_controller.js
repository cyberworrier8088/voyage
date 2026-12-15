import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"
import { blip, preload, voice } from "sound"

const EDGE = 8
// A step body writes {gem} where the gem icon goes; one private-use character stands in for it so typing can't split it.
const GEM = "{gem}"
const GEM_MARK = String.fromCharCode(0xE000)
const clamp = (value, size, from, to) => Math.max(from + EDGE, Math.min(value, to - size - EDGE))

export default class extends Controller {
  static targets = ["ring", "card", "title", "body", "typed", "untyped", "count", "back", "next", "skip", "hint", "gem",
                    "sprite"]
  static values = { steps: Array, seenUrl: String, boardUrl: String, seenOnOpen: Boolean, guide: String,
                    sprites: Object, startOn: String }

  static PAD = 8
  static GAP = 32
  static SPEED = 62
  static BLIP_GAP = 55
  static BLIP_ON = /[\p{L}\p{N}]/u
  static GUARDED = ["pointerdown", "mousedown", "click", "auxclick"]

  connect() {
    if (this.startOnValue) addEventListener(this.startOnValue, this.start, { once: true })
    else this.start()
  }

  start = () => {
    this.steps = this.resolve()

    if (this.steps.length === 0) return this.finish()

    preload("blip")
    Object.values(this.spritesValue).forEach((src) => { new Image().src = src })
    this.voice = voice(this.guideValue)
    this.index = 0
    // Tracks which step `draw` last wrote text for, so scroll/resize redraws don't re-announce the same step and steal focus.
    this.said = null
    this.watcher = new ResizeObserver(this.schedule)
    this.watcher.observe(document.documentElement)
    this.element.hidden = false
    this.draw()

    addEventListener("resize", this.schedule)
    addEventListener("scroll", this.schedule, { capture: true, passive: true })
    document.addEventListener("keydown", this.onKeydown)
    document.addEventListener("input", this.syncNext)
    document.addEventListener("tour:changed", this.rebuild)
    for (const type of this.constructor.GUARDED) document.addEventListener(type, this.guard, { capture: true })
    addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.addEventListener("book:toggle", this.onBookToggle)
    document.addEventListener("transitionend", this.schedule)

    // Marks the tour seen as soon as it's shown, not only on finish, so leaving mid-tour doesn't show it again.
    if (this.seenOnOpenValue) this.markSeen()
  }

  disconnect() {
    if (this.startOnValue) removeEventListener(this.startOnValue, this.start)
    cancelAnimationFrame(this.frame)
    cancelAnimationFrame(this.typingFrame)
    document.documentElement.classList.remove("tour-locked", "tour-docked")
    this.mark(null)
    this.watcher?.disconnect()
    removeEventListener("resize", this.schedule)
    removeEventListener("scroll", this.schedule, { capture: true })
    document.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("input", this.syncNext)
    document.removeEventListener("tour:changed", this.rebuild)
    for (const type of this.constructor.GUARDED) document.removeEventListener(type, this.guard, { capture: true })
    removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.removeEventListener("book:toggle", this.onBookToggle)
    document.removeEventListener("transitionend", this.schedule)
  }

  // An open step lets clicks through the shade; only the target (and any dialog it opens) may take them.
  guard = (event) => {
    const target = event.target instanceof Element ? event.target : null
    if (this.typing && !target?.closest("button")) this.settle()

    const step = this.steps[this.index]
    if (!this.open || !step?.node?.isConnected) return

    if (step.node.contains(target)) {
      if (step.finish_on_click && event.type === "click") this.finish()
      return
    }
    if (!target || this.element.contains(target) || target.closest("dialog[open]")) return

    event.preventDefault()
    event.stopPropagation()
  }

  resolve() {
    return this.stepsValue
      .map((step) => ({ ...step, node: step.target ? this.locate(step.target) : null }))
      .filter((step) => step.node || !step.target)
  }

  // A selector list can match a control that is only shown on some screen sizes; take the one shown.
  locate(selector) {
    const nodes = [...document.querySelectorAll(selector)]
    return nodes.find((node) => node.checkVisibility({ visibilityProperty: true })) ?? nodes[0] ?? null
  }

  rebuild = () => {
    const here = this.steps[this.index]?.target

    this.steps = this.resolve()
    if (this.steps.length === 0) return this.finish()

    const found = this.steps.findIndex((step) => step.target === here)
    this.index = found >= 0 ? found : Math.min(this.index, this.steps.length - 1)
    this.said = null
    this.draw()
  }

  next() {
    if (this.typing) return this.settle()
    if (this.blocked) return
    if (this.index + 1 < this.steps.length) this.move(1)
    else this.finish()
  }

  back() {
    if (this.index <= 0) return
    if (this.steps[this.index - 1]?.await_journal) this.closeJournal()
    this.move(-1)
  }

  closeJournal() {
    const book = document.querySelector(".home-book.is-open")
    if (book) this.application.getControllerForElementAndIdentifier(book, "book")?.close(null, { instant: true })
  }

  move(by) {
    this.index += by
    this.draw()
  }

  onKeydown = (event) => {
    if (event.key === "Escape" && !this.held && this.hasSkipTarget) return this.skipTarget.click()

    if (this.typing && (event.key === "Enter" || event.key === " ") && document.activeElement === this.cardTarget) {
      event.preventDefault()
      this.settle()
    }
  }

  type(text) {
    cancelAnimationFrame(this.typingFrame)
    this.text = text.replaceAll(GEM, GEM_MARK)
    this.bodyTarget.textContent = text.replaceAll(`${GEM} `, "")

    if (!enabled(SETTINGS.typing) || text.length === 0) return this.settle()

    this.typing = true
    this.typedAt = null
    this.shown = 0
    this.blippedAt = -Infinity
    this.write(this.typedTarget, "")
    this.write(this.untypedTarget, this.text)
    this.element.classList.add("tour--typing")
    this.typingFrame = requestAnimationFrame(this.tick)
  }

  write(node, text) {
    const [ first, ...rest ] = text.split(GEM_MARK)
    node.replaceChildren(first, ...rest.flatMap((part) => [ this.gemTarget.content.cloneNode(true), part ]))
  }

  tick = (now) => {
    const { SPEED, BLIP_GAP, BLIP_ON } = this.constructor
    if (this.typedAt === null) this.typedAt = now

    const wanted = Math.min(this.text.length, Math.floor(((now - this.typedAt) / 1000) * SPEED))
    const fresh = this.text.slice(this.shown, wanted)

    this.write(this.typedTarget, this.text.slice(0, wanted))
    this.write(this.untypedTarget, this.text.slice(wanted))
    this.shown = wanted

    if (now - this.blippedAt >= BLIP_GAP && BLIP_ON.test(fresh)) {
      blip(this.voice)
      this.blippedAt = now
    }

    if (wanted >= this.text.length) return this.settle()

    this.typingFrame = requestAnimationFrame(this.tick)
  }

  settle() {
    cancelAnimationFrame(this.typingFrame)
    const wasTyping = this.typing

    this.typing = false
    this.write(this.typedTarget, this.text)
    this.write(this.untypedTarget, "")
    this.element.classList.remove("tour--typing")

    const ready = !this.nextTarget.hidden && !this.nextTarget.disabled
    if (wasTyping && ready && document.activeElement === this.cardTarget) this.nextTarget.focus({ preventScroll: true })
  }

  onSettingsChanged = () => {
    if (this.typing && !enabled(SETTINGS.typing)) this.settle()
  }

  onBookToggle = (event) => {
    if (!event.detail.open || !this.steps[this.index]?.await_journal) return

    this.settle()
    this.next()
  }

  get held() {
    const step = this.steps[this.index]
    if (step?.await_journal && document.querySelector(".home-book.is-open")) return false

    return Boolean(step?.hold)
  }

  get required() {
    return (this.steps[this.index]?.require || [])
      .map((selector) => document.querySelector(selector))
      .filter(Boolean)
  }

  get blocked() {
    return this.required.some((field) => field.value.trim() === "")
  }

  get open() {
    return this.held || this.required.length > 0 || Boolean(this.steps[this.index]?.open)
  }

  syncNext = () => {
    const blocked = this.blocked

    this.nextTarget.disabled = blocked
    this.hintTarget.hidden = !blocked
    if (this.box !== undefined) this.pose(this.steps[this.index], this.box)
  }

  schedule = () => {
    if (this.frame) return

    this.frame = requestAnimationFrame(() => {
      this.frame = null
      this.draw()
    })
  }

  draw = () => {
    const step = this.steps[this.index]
    const { PAD } = this.constructor
    const arrived = this.said !== this.index

    if (arrived) step.node?.dispatchEvent(new CustomEvent("tour:reveal", { bubbles: true }))
    if (arrived && this.offscreen(step.node)) step.node.scrollIntoView({ block: "nearest", inline: "nearest" })
    const box = step.node?.isConnected ? step.node.getBoundingClientRect() : null
    if (arrived) this.watch(step.node)
    if (arrived) this.mark(step.hold ? step.node : null)

    this.ringTarget.hidden = !box
    this.element.classList.toggle("tour--whole", !box)
    if (box) this.ring(box)

    this.say(step)
    this.backTarget.hidden = this.index === 0
    // Chrome drops a click whose pressed text node is replaced before release, and the press's own transition triggers a redraw.
    const label = this.index + 1 === this.steps.length ? "Done" : "Next"
    if (this.nextTarget.textContent !== label) this.nextTarget.textContent = label
    this.nextTarget.hidden = this.held
    if (this.hasSkipTarget) this.skipTarget.hidden = this.held
    this.element.classList.toggle("tour--open", this.open)
    this.element.classList.toggle("tour--held", this.held)
    this.syncNext()

    const clean = this.place(step.place, box, this.avoid(step, box))

    if (!clean && this.fits(box)) {
      scrollBy({ top: box.top - PAD - EDGE - this.ceiling, behavior: "instant" })
      if (this.docked) this.lift(step.node)
      const moved = step.node.getBoundingClientRect()
      this.ring(moved)
      this.place(step.place, moved, this.avoid(step, moved))
    }

    this.box = step.node?.isConnected ? step.node.getBoundingClientRect() : null
    this.pose(step, this.box)
    this.pin(box)
  }

  // Cecil stands on the end of the card nearest the target and points at it; the pointing sprites all point
  // right, so a target on his left shows the sprite mirrored.
  pose(step, box) {
    const aim = box ? this.aim(box) : null
    const pose = this.blocked ? "sit-grumpy" : step.pose || aim?.pose || "front"
    const src = this.spritesValue[pose] || this.spritesValue.front

    if (this.spriteTarget.getAttribute("src") !== src) this.spriteTarget.src = src
    this.element.classList.toggle("tour--flipped", Boolean(aim?.flipped))
    this.element.classList.toggle("tour--mirrored", Boolean(step.mirror) || (Boolean(aim) && !aim.flipped && !step.pose))
  }

  aim(box) {
    const card = this.cardTarget.getBoundingClientRect()
    const x = box.left + box.width / 2
    const y = box.top + box.height / 2
    const pose = y < card.top ? "up" : y > card.bottom ? "down" : "right"

    return { pose, flipped: x > card.left + card.width / 2 }
  }

  // The ring stops above the dock, so a tall target scrolled under it doesn't draw a border over the dock.
  ring(box) {
    const { PAD } = this.constructor
    const node = this.steps[this.index].node
    const shaped = [ node, node.firstElementChild ].find((el) => el && parseFloat(getComputedStyle(el).borderRadius) > 0)
    const radius = shaped ? parseFloat(getComputedStyle(shaped).borderRadius) : 0
    const top = box.top - PAD
    const bottom = Math.min(box.bottom + PAD, this.floor - EDGE)

    Object.assign(this.ringTarget.style, {
      top: `${top}px`,
      left: `${box.left - PAD}px`,
      width: `${box.width + PAD * 2}px`,
      height: `${Math.max(bottom - top, 0)}px`,
      borderRadius: radius ? `${Math.min(radius + PAD, 999)}px` : ""
    })
  }

  pin(box) {
    document.documentElement.classList.toggle("tour-locked", this.fits(box))
  }

  // A target inside a scrolling panel, like the journal, doesn't move when the window scrolls.
  lift(node) {
    const over = node.getBoundingClientRect().bottom + this.constructor.PAD - this.room
    if (over <= 0) return

    for (let el = node.parentElement; el && el !== document.body; el = el.parentElement) {
      if (/auto|scroll/.test(getComputedStyle(el).overflowY) && el.scrollHeight > el.clientHeight) {
        el.scrollBy({ top: over, behavior: "instant" })
        return
      }
    }
  }

  fits(box) {
    const { PAD } = this.constructor

    return !box || box.height + PAD * 2 <= this.floor - this.ceiling
  }

  say(step) {
    if (this.said === this.index) return
    this.said = this.index

    this.titleTarget.textContent = step.title
    this.type(step.body)
    this.countTarget.textContent = `${this.index + 1} of ${this.steps.length}`
    this.hintTarget.textContent = step.hint || ""

    // The card sits after the page in tab order, so a step that asks for typing focuses its first empty field instead.
    const empty = this.required.find((field) => field.value.trim() === "")
    if (empty) empty.focus({ preventScroll: true })
    else if (!this.held) this.cardTarget.focus({ preventScroll: true })
  }

  mark(node) {
    this.marked?.classList.remove("is-tour-target")
    this.marked = node?.isConnected ? node : null
    this.marked?.classList.add("is-tour-target")
  }

  watch(node) {
    if (this.watched) this.watcher.unobserve(this.watched)
    this.watched = node?.isConnected ? node : null
    if (this.watched) this.watcher.observe(this.watched)
  }

  get floor() {
    const bar = this.dock
    return bar && bar.bottom >= innerHeight - 1 && bar.top > innerHeight / 2 ? bar.top : innerHeight
  }

  get ceiling() {
    const band = this.fixed(".band")
    return band && band.bottom < innerHeight / 2 ? band.bottom : 0
  }

  get dock() {
    return this.fixed(".dock")
  }

  fixed(selector) {
    const node = document.querySelector(selector)
    return node && getComputedStyle(node).position === "fixed" ? node.getBoundingClientRect() : null
  }

  offscreen(node) {
    if (!node?.isConnected) return false

    const box = node.getBoundingClientRect()
    return box.top < this.ceiling || box.bottom > this.room
  }

  get docked() {
    return matchMedia("(width < 48rem) or (height < 40rem)").matches
  }

  get room() {
    return this.docked ? this.floor - this.cardTarget.offsetHeight : this.floor
  }

  avoid(step, box) {
    const { GAP } = this.constructor
    const nodes = (step.require || []).map((selector) => document.querySelector(selector)).filter(Boolean)
    const groups = nodes.map((node) => node.parentElement?.querySelector("label") ? node.parentElement : node)
    const boxes = groups.length ? groups.map((node) => node.getBoundingClientRect()) : (box ? [ box ] : [])
    const kept = boxes.map((b) => ({ top: b.top - GAP, left: b.left - GAP, bottom: b.bottom + GAP, right: b.right + GAP }))

    // The desktop dock floats over the page, so the card steers around it like a second target.
    const dock = this.docked ? null : this.dock
    return dock ? [ ...kept, dock ] : kept
  }

  place(side, box, avoid) {
    const { GAP } = this.constructor
    const card = this.cardTarget.getBoundingClientRect()
    const set = (at) => {
      this.cardTarget.style.top = `${at.top}px`
      this.cardTarget.style.left = `${at.left}px`
    }

    const overlap = (at) => avoid.reduce((sum, b) => {
      const height = Math.min(at.top + card.height, b.bottom) - Math.max(at.top, b.top)
      const width = Math.min(at.left + card.width, b.right) - Math.max(at.left, b.left)
      return sum + Math.max(0, height) * Math.max(0, width)
    }, 0)

    const html = document.documentElement
    html.classList.toggle("tour-docked", this.docked)
    html.style.setProperty("--tour-docked-height", `${card.height + innerHeight - this.floor}px`)

    if (this.docked) {
      const at = { top: this.floor - card.height, left: 0 }
      set(at)
      return overlap(at) === 0
    }

    if (!box) {
      set({ top: this.ceiling + (this.floor - this.ceiling - card.height) / 2, left: (innerWidth - card.width) / 2 })
      return true
    }

    const positions = {
      right: () => ({ top: box.top, left: box.right + GAP }),
      left: () => ({ top: box.top, left: box.left - card.width - GAP }),
      top: () => ({ top: box.top - card.height - GAP, left: box.left }),
      bottom: () => ({ top: box.bottom + GAP, left: box.left })
    }
    const opposite = { right: "left", left: "right", top: "bottom", bottom: "top" }
    const order = [ ...new Set([ side, opposite[side], "bottom", "right", "left", "top" ].filter((s) => positions[s])) ]

    let best = null

    for (const where of order) {
      const raw = positions[where]()
      const at = { top: clamp(raw.top, card.height, this.ceiling, this.floor), left: clamp(raw.left, card.width, 0, innerWidth) }
      const area = overlap(at)

      if (area === 0) {
        set(at)
        return true
      }
      if (!best || area < best.area) best = { ...at, area }
    }

    set(best)
    return false
  }

  // The overlay closes regardless of whether markSeen succeeds, so a failed request can't lock the screen.
  finish() {
    document.documentElement.classList.remove("tour-locked", "tour-docked")
    this.element.remove()
    this.dispatch("finished", { target: window })
    this.markSeen().then(() => this.redrawBoard())
  }

  // POST, not GET, so a link prefetch can't mark the tour seen.
  markSeen() {
    if (!this.seenUrlValue) return Promise.resolve()

    return fetch(this.seenUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      credentials: "same-origin"
    }).catch(() => {})
  }

  redrawBoard() {
    const frame = document.getElementById("quest_board")
    if (!frame || !this.hasBoardUrlValue) return

    frame.classList.add("is-paying")
    frame.addEventListener("turbo:frame-load", () => {
      const travel = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--dur-travel")) || 0
      setTimeout(() => frame.classList.remove("is-paying"), travel + 50)
    }, { once: true })
    frame.src = this.boardUrlValue
  }
}
