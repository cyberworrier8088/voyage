import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"

// Visual-novel stage: types dialogue one line at a time, advances on click,
// swaps backdrops, shows choices, then opens the prompt.
//
// Progressive enhancement over server-rendered HTML: all lines render at
// once with speaker labels, `connect` adds `scene--js` to hide/fold them.
// If this fails to load, the page still works as a full plain read.
export default class extends Controller {
  static targets = ["line", "lines", "speaker", "caret", "modal", "backdrop", "box", "choice",
                    "choices", "crier"]
  // `open`: true when this step was already answered (failed submit, retry),
  // so the scene jumps to the end instead of replaying read lines.
  // `you`/`npc`: nameplates for lines this controller writes client-side.
  static values = { open: Boolean, you: String, npc: String }

  static SPEED = 62 // characters/sec; a click always lands the rest instantly

  connect() {
    if (this.lineTargets.length === 0) return

    this.element.classList.add("scene--js")
    this.index = 0
    this.finished = false
    this.chosen = false
    this.initialBackground = this.hasBackdropTarget ? this.backdropTarget.src : null
    // Blanked text nodes + their original text, so settle() is one pass, not a DOM hunt.
    this.typed = []
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)

    if (this.openValue) {
      this.index = this.lineTargets.length - 1
      // { type: false }: land instantly, don't retype a line already read (failed submit retry).
      this.paint({ type: false })
      this.finish({ focus: false })
    } else {
      if (this.hasModalTarget) this.modalTarget.hidden = true
      this.paint()
    }
  }

  disconnect() {
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    // Turbo caches the DOM as-is; restore it to the server-rendered state so a
    // cached page doesn't come back mid-type with dialogue still hidden.
    this.typingLine = null
    this.settle()

    this.element.classList.remove("scene--js")
    this.lineTargets.forEach((line) => {
      if (line.dataset.sceneWritten) line.remove()
      else line.hidden = false
    })
    if (this.hasModalTarget) this.modalTarget.hidden = false
    if (this.hasChoicesTarget) this.choicesTarget.hidden = true
    if (this.hasBackdropTarget && this.initialBackground) {
      this.backdropTarget.src = this.initialBackground
    }
  }

  advance(event) {
    // Clicks on the modal/choices are theirs, not a "next line" request.
    if (event?.target?.closest?.("[data-scene-target='modal'], [data-scene-target='choices']")) return
    if (this.finished) return

    // First click lands the current line, second click advances.
    if (this.typing) return this.settle()

    if (this.index >= this.lineTargets.length - 1) {
      return this.hasChoicesTarget && !this.chosen ? this.ask() : this.finish()
    }

    this.index += 1
    this.paint()
  }

  ask() {
    this.choicesTarget.hidden = false
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    this.focusChoice(0)
  }

  pick(event) {
    event.stopPropagation()

    const chosen = event.currentTarget
    this.chosen = true
    this.choicesTarget.hidden = true

    // A radio group has no single id to set .value on, so a matching option
    // is looked up by its own data-choice-field/value and checked instead.
    const radio = chosen.dataset.field &&
      document.querySelector(`[data-choice-field="${chosen.dataset.field}"][value="${chosen.dataset.value}"]`)
    const field = !radio && chosen.dataset.field && document.getElementById(chosen.dataset.field)
    if (radio) {
      radio.checked = true
      radio.dispatchEvent(new Event("change", { bubbles: true }))
    } else if (field) {
      field.value = chosen.dataset.value
      field.dispatchEvent(new Event("change", { bubbles: true }))
    }

    this.write({ side: "you", speaker: this.youValue, text: chosen.dataset.say })
    if (chosen.dataset.reply) {
      this.write({ side: "npc", speaker: this.npcValue, text: chosen.dataset.reply })
    }

    if (this.hasCaretTarget) this.caretTarget.hidden = false
    this.index += 1
    this.paint()
  }

  navigate(event) {
    const keys = { ArrowDown: 1, ArrowUp: -1, Home: "first", End: "last" }
    const step = keys[event.key]
    if (step === undefined) return

    event.preventDefault()
    event.stopPropagation()

    const count = this.choiceTargets.length
    const here = this.choiceTargets.indexOf(event.currentTarget)

    if (step === "first") return this.focusChoice(0)
    if (step === "last") return this.focusChoice(count - 1)

    this.focusChoice((here + step + count) % count)
  }

  // Roving tabindex: one tab stop for the menu, arrows move within it.
  focusChoice(index) {
    this.choiceTargets.forEach((choice, i) => {
      choice.tabIndex = i === index ? 0 : -1
    })
    this.choiceTargets[index]?.focus()
  }

  write({ side, speaker, text }) {
    const line = document.createElement("div")
    line.className = "scene__line"
    line.dataset.sceneTarget = "line"
    line.dataset.sceneWritten = "true"
    line.dataset.side = side
    line.dataset.speaker = speaker
    line.hidden = true

    const label = document.createElement("span")
    label.className = "scene__line-speaker"
    label.textContent = speaker

    const body = document.createElement("div")
    body.className = "scene__line-body"
    body.textContent = text

    line.append(label, body)
    this.linesTarget.append(line)
  }

  paint({ type = true } = {}) {
    const line = this.lineTargets[this.index]
    if (!line) return

    this.settle()
    this.lineTargets.forEach((other, i) => (other.hidden = i !== this.index))
    this.element.dataset.side = line.dataset.side || "npc"

    if (this.hasSpeakerTarget) this.speakerTarget.textContent = line.dataset.speaker || ""
    this.repaintBackdrop()
    // If not typing, announce now; a typed line is announced by settle() instead.
    if (!(type && this.type(line))) this.cry(line)
  }

  // Announces speaker + line together since the nameplate isn't in the box's reading order.
  cry(line) {
    if (!this.hasCrierTarget) return

    const body = line.querySelector(".scene__line-body")?.textContent?.trim()
    if (!body) return

    this.crierTarget.textContent = [ line.dataset.speaker, body ].filter(Boolean).join(": ")
  }

  // --- Typing ---------------------------------------------------------------

  // Walks text nodes (not innerHTML) so markup like <strong> isn't retyped char by char.
  type(line) {
    if (!enabled(SETTINGS.typing)) return

    const body = line.querySelector(".scene__line-body")
    if (!body) return

    const walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT)
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      if (node.data.length === 0) continue
      this.typed.push({ node, text: node.data })
      node.data = ""
    }
    if (this.typed.length === 0) return

    this.typing = true
    this.element.dataset.typing = "true"
    // Caret means "more to read, click to advance" — hide it while still typing.
    if (this.hasCaretTarget) this.caretTarget.hidden = true

    this.typingLine = line
    this.typedAt = null
    this.frame = requestAnimationFrame(this.tick)
    return true
  }

  // Clock-driven, not per-frame count, so speed is refresh-rate independent
  // and a dropped frame is caught up rather than lost.
  tick = (now) => {
    if (this.typedAt === null) this.typedAt = now

    const wanted = Math.floor(((now - this.typedAt) / 1000) * this.constructor.SPEED)
    let left = wanted

    for (const { node, text } of this.typed) {
      if (left <= 0) {
        node.data = ""
        continue
      }
      node.data = text.slice(0, left)
      left -= text.length
    }

    if (left > 0) return this.settle()

    this.frame = requestAnimationFrame(this.tick)
  }

  // Idempotent; ends a line however it got there (typed out, clicked, or interrupted).
  settle() {
    cancelAnimationFrame(this.frame)
    this.typed?.forEach(({ node, text }) => (node.data = text))
    this.typed = []
    this.typing = false
    delete this.element.dataset.typing
    // Announced here (not when the line appeared) so the aria-live region
    // fires once the text is actually complete, not ahead of the typewriter.
    if (this.typingLine) {
      this.cry(this.typingLine)
      this.typingLine = null
    }

    // Caret hidden while choices are showing or the scene has finished — click no longer means "next line".
    const asking = this.hasChoicesTarget && !this.choicesTarget.hidden
    if (this.hasCaretTarget && !this.finished && !asking) this.caretTarget.hidden = false
  }

  // Disabling typing mid-line lands it now; enabling it doesn't retype the current line.
  onSettingsChanged = () => {
    if (this.typing && !enabled(SETTINGS.typing)) this.settle()
  }

  // Uses the last backdrop set by any prior line up to this index, not just
  // this line's own — so jumping straight to the end (openValue) still lands
  // on the right backdrop.
  repaintBackdrop() {
    if (!this.hasBackdropTarget) return

    const seen = this.lineTargets
      .slice(0, this.index + 1)
      .map((line) => line.dataset.background)
      .filter(Boolean)

    this.backdropTarget.src = seen.at(-1) || this.initialBackground
  }

  finish({ focus = true } = {}) {
    this.settle()
    this.finished = true
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    if (this.hasChoicesTarget) this.choicesTarget.hidden = true
    if (!this.hasModalTarget) return

    this.modalTarget.hidden = false
    if (focus) this.modalTarget.querySelector("input, select, textarea, button, a")?.focus()
  }
}
