import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"
import { blip, preload, press, voice } from "sound"

export default class extends Controller {
  static targets = ["line", "lines", "speaker", "caret", "modal", "backdrop", "box", "choice",
                    "choices", "crier"]
  static values = { open: Boolean, repeat: Boolean, you: String, npc: String,
                    youVoice: String, npcVoice: String }

  static SPEED = 62
  static BLIP_GAP = 55
  static BLIP_ON = /[\p{L}\p{N}]/u

  connect() {
    if (this.lineTargets.length === 0) return

    this.element.classList.add("scene--js")
    this.index = 0
    this.finished = false
    this.chosen = false
    this.initialBackground = this.hasBackdropTarget ? this.backdropTarget.src : null
    this.typed = []
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    preload("press", "blip", ...new Set([ this.youVoiceValue, this.npcVoiceValue ].filter(Boolean)))

    if (this.openValue) {
      this.index = this.lineTargets.length - 1
      this.paint({ type: false })
      this.finish({ focus: false })
    } else {
      if (this.hasModalTarget) this.modalTarget.hidden = true
      this.paint()
    }
  }

  disconnect() {
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    // Turbo caches the DOM as-is; reset it on disconnect so a cached page doesn't come back mid-type with dialogue hidden.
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
    if (event?.target?.closest?.("[data-scene-target='modal'], [data-scene-target='choices']")) return
    if (this.finished) return

    press()
    if (this.typing) return this.settle()

    if (this.index >= this.lineTargets.length - 1) {
      return this.hasChoicesTarget && (!this.chosen || this.repeatValue) ? this.ask() : this.finish()
    }

    this.index += 1
    this.paint()
  }

  ask() {
    this.choicesTarget.hidden = false
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    const fresh = this.choiceTargets.findIndex(choice => !choice.classList.contains("is-said"))
    this.focusChoice(fresh < 0 ? 0 : fresh)
  }

  pick(event) {
    event.stopPropagation()
    press()

    const chosen = event.currentTarget
    this.chosen = true
    this.choicesTarget.hidden = true
    if (this.repeatValue) chosen.classList.add("is-said")

    // A radio group has no single id to set .value on, so the matching option is found by data-choice-field/value and checked instead.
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

    this.write({ side: "you", speaker: this.youValue, voice: this.youVoiceValue, text: chosen.dataset.say })
    if (chosen.dataset.reply) {
      this.write({ side: "npc", speaker: this.npcValue, voice: this.npcVoiceValue, text: chosen.dataset.reply })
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

  write({ side, speaker, voice, text }) {
    const line = document.createElement("div")
    line.className = "scene__line"
    line.dataset.sceneTarget = "line"
    line.dataset.sceneWritten = "true"
    line.dataset.side = side
    line.dataset.speaker = speaker
    if (voice) line.dataset.voice = voice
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
    if (!(type && this.type(line))) this.cry(line)
  }

  cry(line) {
    if (!this.hasCrierTarget) return

    const body = line.querySelector(".scene__line-body")?.textContent?.trim()
    if (!body) return

    this.crierTarget.textContent = [ line.dataset.speaker, body ].filter(Boolean).join(": ")
  }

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
    if (this.hasCaretTarget) this.caretTarget.hidden = true

    this.typingLine = line
    this.typedAt = null
    this.shown = 0
    this.blippedAt = -Infinity
    this.voice = voice(line.dataset.speaker, line.dataset.voice)
    this.start()
    return true
  }

  // A scene inside a closed panel (the shop dock) waits until it is shown, so typing and blips don't run unseen.
  start() {
    if (this.element.checkVisibility?.() ?? this.element.offsetParent !== null) {
      this.frame = requestAnimationFrame(this.tick)
      return
    }

    this.watcher = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return

      this.unwatch()
      this.frame = requestAnimationFrame(this.tick)
    })
    this.watcher.observe(this.element)
  }

  unwatch() {
    this.watcher?.disconnect()
    this.watcher = null
  }

  tick = (now) => {
    if (this.typedAt === null) this.typedAt = now

    const wanted = Math.floor(((now - this.typedAt) / 1000) * this.constructor.SPEED)
    let left = wanted
    let fresh = ""

    for (const { node, text } of this.typed) {
      if (left <= 0) {
        node.data = ""
        continue
      }
      fresh += text.slice(Math.max(0, this.shown - (wanted - left)), left)
      node.data = text.slice(0, left)
      left -= text.length
    }

    if (now - this.blippedAt >= this.constructor.BLIP_GAP && this.constructor.BLIP_ON.test(fresh)) {
      blip(this.voice)
      this.blippedAt = now
    }
    this.shown = wanted

    if (left > 0) return this.settle()

    this.frame = requestAnimationFrame(this.tick)
  }

  settle() {
    cancelAnimationFrame(this.frame)
    this.unwatch()
    this.typed?.forEach(({ node, text }) => (node.data = text))
    this.typed = []
    this.typing = false
    delete this.element.dataset.typing
    // Announced here, not when the line appears, so the aria-live region fires once typing is complete.
    if (this.typingLine) {
      this.cry(this.typingLine)
      this.typingLine = null
    }

    const asking = this.hasChoicesTarget && !this.choicesTarget.hidden
    if (this.hasCaretTarget && !this.finished && !asking) this.caretTarget.hidden = false
  }

  onSettingsChanged = () => {
    if (this.typing && !enabled(SETTINGS.typing)) this.settle()
  }

  // Uses the last backdrop set by any prior line up to this index, so jumping straight to the end still lands on the right backdrop.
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
