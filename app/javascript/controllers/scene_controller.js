import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"

// The visual-novel stage. Types one line of dialogue at a time, advances on a
// click anywhere on the scene, swaps the backdrop when a line asks for one,
// offers you something to say back where the scene has answers to pick from,
// and opens the prompt (the form, or the link out) once the talking is done.
//
// Everything below is an enhancement of a page that already works. The server
// renders every line at once, each labelled with who said it, and the prompt
// open underneath; the first thing `connect` does is add `scene--js`, which is
// what hides the labels and folds the lines down to one. With this file missing
// or broken you get the whole scene as a single read, which is slower and
// perfectly usable, and never a blank stage with a dead click target.
export default class extends Controller {
  static targets = ["line", "lines", "speaker", "caret", "modal", "backdrop", "box", "choice",
                    "choices", "crier"]
  // `open` skips the talking: set when you have answered this step before, so a
  // failed submit or a roll of the dice does not replay four lines you have
  // already read. `you` and `npc` are the two nameplates, for the beats this
  // file writes itself: picking an answer puts your line and his reply in the
  // box, and the server rendered neither.
  static values = { open: Boolean, you: String, npc: String }

  // Characters a second. Fast enough that nobody who reads quickly is kept
  // waiting on a short line, slow enough that the box reads as somebody
  // talking. A click lands the rest of the line instantly either way, so this
  // is a floor on the flourish and never a ceiling on the reader.
  static SPEED = 62

  connect() {
    if (this.lineTargets.length === 0) return

    this.element.classList.add("scene--js")
    this.index = 0
    this.finished = false
    this.chosen = false
    this.initialBackground = this.hasBackdropTarget ? this.backdropTarget.src : null
    // Every text node this controller has blanked, and what was in it, so that
    // settling is one pass over a list instead of a hunt through the DOM.
    this.typed = []
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)

    if (this.openValue) {
      this.index = this.lineTargets.length - 1
      // Landed on, not typed out: this is the path a failed submit takes, and
      // watching the last line of a scene you have already read type itself out
      // before you can fix the field you got wrong is a flourish become a tax.
      this.paint({ type: false })
      this.finish({ focus: false })
    } else {
      if (this.hasModalTarget) this.modalTarget.hidden = true
      this.paint()
    }
  }

  disconnect() {
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    // Turbo caches the page as it stands. Left alone, the cached copy comes back
    // with a line bitten off mid-word, most of its dialogue hidden and no
    // controller left to unhide it, and last time's answer still in the middle
    // of it. Everything below puts the page back the way the server sent it.
    // Nothing is announced on the way out: the page is leaving.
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
    // Clicks inside the prompt or on the answers belong to them: one holds a
    // form and the other is a menu, and neither is a request for the next line.
    if (event?.target?.closest?.("[data-scene-target='modal'], [data-scene-target='choices']")) return
    if (this.finished) return

    // The first click lands the line, the second moves on. Every text box in
    // every game does this, and doing it the other way, skipping a line the
    // reader has only seen half of, is the one thing a typing effect can do
    // that is genuinely worse than no typing effect.
    if (this.typing) return this.settle()

    if (this.index >= this.lineTargets.length - 1) {
      return this.hasChoicesTarget && !this.chosen ? this.ask() : this.finish()
    }

    this.index += 1
    this.paint()
  }

  // Puts the answers on screen and hands the keyboard the first of them, so
  // the arrow keys work without a hunt for where the focus went.
  ask() {
    this.choicesTarget.hidden = false
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    this.focusChoice(0)
  }

  // Answering. Your line goes in the box, his reply behind it, and the part of
  // the form the answer just filled in is filled in. You can still change it
  // in the panel, which is why this is allowed to be a convenience.
  pick(event) {
    event.stopPropagation()

    const chosen = event.currentTarget
    this.chosen = true
    this.choicesTarget.hidden = true

    const field = chosen.dataset.field && document.getElementById(chosen.dataset.field)
    if (field) {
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

  // Up and down the list, wrapping, with Home and End for the ends of it. The
  // options are real buttons, so Enter and Space are already the browser's.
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

  // A roving tabindex: one stop for the whole menu, and the arrows move within
  // it. Tabbing through four options one at a time is what this replaces.
  focusChoice(index) {
    this.choiceTargets.forEach((choice, i) => {
      choice.tabIndex = i === index ? 0 : -1
    })
    this.choiceTargets[index]?.focus()
  }

  // Builds a beat the server never rendered and appends it, so everything
  // downstream (the index, the nameplate, the sides) keeps working on it
  // exactly as it does on the written ones.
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

  // Puts the scene on whatever line the index is pointing at: the right line
  // visible, the nameplate saying who is talking, the speaker lit and the other
  // dimmed, and the backdrop swapped if this beat happens somewhere else.
  paint({ type = true } = {}) {
    const line = this.lineTargets[this.index]
    if (!line) return

    this.settle()
    this.lineTargets.forEach((other, i) => (other.hidden = i !== this.index))
    this.element.dataset.side = line.dataset.side || "npc"

    if (this.hasSpeakerTarget) this.speakerTarget.textContent = line.dataset.speaker || ""
    this.repaintBackdrop()
    // A line that is not being typed is already whole on screen, so it is said
    // now. One that is gets said by `settle`, the moment it finishes arriving.
    if (!(type && this.type(line))) this.cry(line)
  }

  // The line as one announcement, with who said it, because the nameplate that
  // carries that on screen is not in the reading order of the box.
  cry(line) {
    if (!this.hasCrierTarget) return

    const body = line.querySelector(".scene__line-body")?.textContent?.trim()
    if (!body) return

    this.crierTarget.textContent = [ line.dataset.speaker, body ].filter(Boolean).join(": ")
  }

  // --- Typing ---------------------------------------------------------------

  // Letter by letter, across the line's text nodes in document order. Text nodes
  // and not `innerHTML`, because a line is allowed to have markup in it and
  // retyping the markup a character at a time spends most of the animation
  // halfway through a `<strong>`.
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
    // The caret means "there is more, click on"; while a line is still arriving
    // that is not what the click does, so it waits.
    if (this.hasCaretTarget) this.caretTarget.hidden = true

    this.typingLine = line
    this.typedAt = null
    this.frame = requestAnimationFrame(this.tick)
    return true
  }

  // Driven off the clock rather than off a per-frame character count, so the
  // line arrives at the same speed on a 60Hz laptop and a 144Hz monitor, and a
  // frame the browser drops is caught up on rather than lost.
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

  // The end of a line, however it got there: typed out, clicked through, or
  // navigated away from mid-word. Idempotent, and safe from `disconnect`.
  settle() {
    cancelAnimationFrame(this.frame)
    this.typed?.forEach(({ node, text }) => (node.data = text))
    this.typed = []
    this.typing = false
    delete this.element.dataset.typing
    // Said here rather than when the line went up, because a polite region read
    // out at the same moment the typewriter starts is a reader running ahead of
    // the stage: they are told the line, then watch it arrive. Landing it early
    // by clicking gets it early too, which is the same bargain the eye gets.
    if (this.typingLine) {
      this.cry(this.typingLine)
      this.typingLine = null
    }

    // Not while the answers are up and not once the talking is over: in both of
    // those the click has already stopped meaning "next line".
    const asking = this.hasChoicesTarget && !this.choicesTarget.hidden
    if (this.hasCaretTarget && !this.finished && !asking) this.caretTarget.hidden = false
  }

  // Switching typing off lands the line being typed *now*. Switching it on
  // waits for the next one: retyping a line already being read is a flourish
  // arriving too late to be one.
  onSettingsChanged = () => {
    if (this.typing && !enabled(SETTINGS.typing)) this.settle()
  }

  // The backdrop is the last one any beat up to here asked for, not the one
  // this beat asks for: a scene that moves to the workbench stays at the
  // workbench for the three lines said there, and jumping straight to the last
  // line, which is what `open` does, lands on the right backdrop.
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
    // Straight into the first thing you can fill in, so answering does not
    // start with a hunt for where the cursor went.
    if (focus) this.modalTarget.querySelector("input, select, textarea, button, a")?.focus()
  }
}
