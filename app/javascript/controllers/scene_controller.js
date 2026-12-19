import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, chosen, enabled, reducedMotion } from "settings"
import { ambience, blip, hush, preload, press, silence, voice } from "sound"

export default class extends Controller {
  static targets = ["line", "lines", "speaker", "caret", "modal", "ask", "backdrop", "box", "choice",
                    "choices", "menu", "crier", "figure"]
  static values = { open: Boolean, repeat: Boolean, fadeIn: Boolean, ambience: String, you: String,
                    npc: String, youVoice: String, npcVoice: String, submit: String }

  static SPEED = 62
  static OPENING_DELAY = 3200
  static LOAD_PATIENCE = 4000
  static INTRO_MS = 3000
  static HOLD_WINDOW = 1
  static BRAKE_MS = 3000
  static MIN_RATE = 0.1
  static BLIP_GAP = 55
  static BLIP_ON = /[\p{L}\p{N}]/u
  static PASSIVE_KEYS = ["Tab", "Shift", "Control", "Alt", "Meta", "CapsLock"]

  connect() {
    if (this.lineTargets.length === 0) return

    this.liveBackdrop()
    this.element.classList.add("scene--js")
    this.index = 0
    this.finished = false
    this.chosen = false
    this.picked = null
    this.initialBackground = this.hasBackdropTarget ? this.backdropTarget.dataset.url : null
    this.initialFocus = this.element.dataset.focus
    this.initialFigures = { you: this.element.dataset.figure, npc: this.element.dataset.npcFigure }
    this.stillness = reducedMotion()
    if (this.hasVideoBackdrop && this.backdropTarget.error) this.backdropFailed()
    if (this.stillness && this.hasVideoBackdrop) this.backdropTarget.pause()
    this.typed = []
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.addEventListener("keydown", this.onKeydown)
    preload("press", "blip", ...new Set([ this.youVoiceValue, this.npcVoiceValue ].filter(Boolean)))
    this.loadFigures()
    this.measureBox()

    if (this.openValue) {
      this.index = this.lineTargets.length - 1
      this.paint({ type: false })
      this.finish({ focus: this.hasAskTarget })
    } else {
      if (this.hasModalTarget) this.modalTarget.hidden = true
      if (this.hasAskTarget) this.askTarget.hidden = true
      if (this.fadeInValue && !this.stillness) {
        if (this.hasCaretTarget) this.caretTarget.hidden = true
        this.element.classList.add("scene--waiting")
        this.lineTargets.forEach((line) => (line.hidden = true))
        this.opening = true
        this.reveal()
      } else {
        this.paint()
      }
    }
  }

  // Hidden figures are lazy so they don't compete with the scene's first paint; fetch them once the shown ones are in.
  loadFigures() {
    const shown = this.figureTargets.filter((figure) => !figure.hidden)
    Promise.all(shown.map((figure) => figure.decode().catch(() => {}))).then(() => {
      this.figureTargets.forEach((figure) => (figure.loading = "eager"))
    })
  }

  disconnect() {
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    document.removeEventListener("keydown", this.onKeydown)
    this.boxWatcher?.disconnect()
    this.boxWatcher = null
    cancelAnimationFrame(this.measured)
    this.measured = null
    this.element.classList.remove("scene--measured")
    this.element.style.removeProperty("--box-height")
    // Turbo caches the DOM as-is; reset it on disconnect so a cached page doesn't come back mid-type with dialogue hidden.
    this.typingLine = null
    this.settle()
    clearTimeout(this.opening)
    clearTimeout(this.loading)
    this.element.classList.remove("scene--revealing", "scene--waiting", "scene--skipped")
    this.skipped = false
    clearTimeout(this.popTimer)
    this.popping = false
    delete this.element.dataset.pop
    delete this.element.dataset.side
    this.release()
    silence({ fade: true })
    if (this.initialFocus) this.element.dataset.focus = this.initialFocus
    else delete this.element.dataset.focus
    this.showFigures()

    this.element.classList.remove("scene--js")
    this.lineTargets.forEach((line) => {
      if (line.dataset.sceneWritten) line.remove()
      else line.hidden = false
    })
    if (this.hasModalTarget) this.modalTarget.hidden = false
    if (this.hasAskTarget) this.askTarget.hidden = false
    if (this.hasChoicesTarget) this.choicesTarget.hidden = true
    this.hurry()
    this.choiceTargets.forEach((choice) => (choice.hidden = false))
    this.menuTargets.forEach((menu) => {
      menu.hidden = false
      delete menu.dataset.said
    })
    if (this.hasBackdropTarget && this.initialBackground) this.setBackdrop(this.initialBackground)
  }

  advance(event) {
    if (event?.target?.closest?.("[data-scene-target='modal'], [data-scene-target='ask'], [data-scene-target='choices']")) return
    if (this.opening) return this.skipOpening()
    if (this.finished || this.popping) return

    // A click event with detail 0 comes from Enter or Space on the focused button.
    if (event?.type === "click") this.byKeyboard = event.detail === 0
    press()
    if (this.typing) return this.settle()

    const name = this.lineTargets[this.index]?.dataset.menu
    const menu = name && this.menuFor(name)
    if (menu && !menu.dataset.said) return this.ask(menu)

    if (this.index >= this.lineTargets.length - 1) {
      const closing = this.menuFor()
      return closing && (!this.chosen || this.repeatValue) ? this.ask(closing) : this.finish()
    }

    this.index += 1
    this.paint()
  }

  // The Continue button is hidden while a line types, which drops focus to the body.
  onKeydown = (event) => {
    if (this.element.getClientRects().length === 0) return
    if (this.opening) {
      const shortcut = event.ctrlKey || event.metaKey || event.altKey
      if (event.repeat || shortcut || this.constructor.PASSIVE_KEYS.includes(event.key)) return
      if (document.activeElement !== document.body) return
      if (event.key === "Enter" || event.key === " ") event.preventDefault()
      return this.skipOpening()
    }
    if (event.key !== "Enter" && event.key !== " ") return
    if (event.repeat || event.defaultPrevented || document.activeElement !== document.body) return
    if (this.finished || document.querySelector("dialog[open]")) return
    if (this.hasChoicesTarget && !this.choicesTarget.hidden) return

    event.preventDefault()
    this.byKeyboard = true
    this.advance()
  }

  // Without a name, the menu that closes the scene.
  menuFor(name) {
    return this.menuTargets.find((menu) => (menu.dataset.name || undefined) === name)
  }

  get menuChoices() {
    return this.choiceTargets.filter((choice) => this.menu?.contains(choice) && !choice.hidden)
  }

  ask(menu) {
    this.menu = menu
    this.menuTargets.forEach((other) => (other.hidden = other !== menu))
    this.choicesTarget.hidden = false
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    this.delay(menu)
    const fresh = this.menuChoices.findIndex(choice => !choice.classList.contains("is-said"))
    this.focusChoice(fresh < 0 ? 0 : fresh)
  }

  // An answer with data-after joins the menu only once that many seconds have passed without a pick.
  delay(menu) {
    this.hurry()
    this.choiceTargets
      .filter((choice) => menu.contains(choice) && choice.dataset.after)
      .forEach((choice) => {
        choice.hidden = true
        this.delays.push(setTimeout(() => (choice.hidden = false), Number(choice.dataset.after) * 1000))
      })
  }

  hurry() {
    this.delays?.forEach(clearTimeout)
    this.delays = []
  }

  pick(event) {
    event.stopPropagation()
    press()
    this.hurry()

    const chosen = event.currentTarget
    this.picked = chosen
    this.choicesTarget.hidden = true
    if (this.menu?.dataset.name) this.menu.dataset.said = "true"
    else this.chosen = true
    if (this.repeatValue) chosen.classList.add("is-said")
    this.cursor = this.lineTargets[this.index]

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

    const { sayYouFigure, sayNpcFigure, replyYouFigure, replyNpcFigure } = chosen.dataset
    this.write({ side: "you", speaker: this.youValue, voice: this.youVoiceValue, text: chosen.dataset.say,
                 youFigure: sayYouFigure, npcFigure: sayNpcFigure })
    if (chosen.dataset.reply) {
      this.write({ side: "npc", speaker: this.npcValue, voice: this.npcVoiceValue, text: chosen.dataset.reply,
                   youFigure: replyYouFigure, npcFigure: replyNpcFigure })
    }

    if (this.hasCaretTarget) this.caretTarget.hidden = false
    // Hiding the menu drops focus to the body; the caret takes it back once the answer is typed.
    this.refocus = true
    this.index += 1
    this.paint()
  }

  navigate(event) {
    const keys = { ArrowDown: 1, ArrowUp: -1, Home: "first", End: "last" }
    const step = keys[event.key]
    if (step === undefined) return

    event.preventDefault()
    event.stopPropagation()

    const choices = this.menuChoices
    const count = choices.length
    const here = choices.indexOf(event.currentTarget)

    if (step === "first") return this.focusChoice(0)
    if (step === "last") return this.focusChoice(count - 1)

    this.focusChoice((here + step + count) % count)
  }

  // Roving tabindex: one tab stop for the menu, arrows move within it.
  focusChoice(index) {
    const choices = this.menuChoices
    choices.forEach((choice, i) => {
      choice.tabIndex = i === index ? 0 : -1
    })
    choices[index]?.focus()
  }

  write({ side, speaker, voice, text, youFigure, npcFigure }) {
    const line = document.createElement("div")
    line.className = "scene__line"
    line.dataset.sceneTarget = "line"
    line.dataset.sceneWritten = "true"
    line.dataset.side = side
    line.dataset.speaker = speaker
    if (voice) line.dataset.voice = voice
    if (youFigure) line.dataset.youFigure = youFigure
    if (npcFigure) line.dataset.npcFigure = npcFigure
    line.hidden = true

    const label = document.createElement("span")
    label.className = "scene__line-speaker"
    label.textContent = speaker

    const body = document.createElement("div")
    body.className = "scene__line-body"
    body.textContent = text

    line.append(label, body)
    // Placed right after the line that asked, not at the end, so a mid-scene answer plays before the script resumes.
    this.cursor.after(line)
    this.cursor = line
  }

  paint({ type = true } = {}) {
    const line = this.lineTargets[this.index]
    if (!line) return

    this.settle()
    const side = line.dataset.side || "npc"
    const bubble = this.element.classList.contains("scene--bubble") && !this.stillness
    if (bubble && this.element.dataset.side && this.element.dataset.side !== side) return this.pop(line, type)

    this.show(line, type)
  }

  // The bubble shrinks away over the last speaker before it grows back over the next one.
  pop(line, type) {
    this.popping = true
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    this.element.dataset.pop = "out"
    const popped = (event) => {
      if (event && event.target !== this.boxTarget) return
      this.boxTarget.removeEventListener("animationend", popped)
      clearTimeout(this.popTimer)
      this.popping = false
      this.element.dataset.pop = "in"
      this.show(line, type)
    }
    this.boxTarget.addEventListener("animationend", popped)
    // A box that is not painting (a hidden panel) never fires animationend.
    this.popTimer = setTimeout(popped, 400)
  }

  show(line, type) {
    this.lineTargets.forEach((other, i) => (other.hidden = i !== this.index))
    this.element.dataset.side = line.dataset.side || "npc"

    if (this.hasSpeakerTarget) this.speakerTarget.textContent = line.dataset.speaker || ""
    this.repaintBackdrop()
    this.showFigures()
    if (!(type && this.type(line))) this.cry(line)
  }

  showFigures() {
    const shown = { you: this.latestFigure("you"), npc: this.latestFigure("npc") }

    this.figureTargets.forEach((figure) => {
      const key = shown[figure.dataset.side]
      if (key) figure.hidden = figure.dataset.key !== key
    })
  }

  latestFigure(side) {
    const key = side === "you" ? "youFigure" : "npcFigure"
    return this.latest(key) || this.initialFigures[side]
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
    this.voice = voice(line.dataset.character || line.dataset.speaker, line.dataset.voice)
    this.start()
    return true
  }

  // A scene inside a closed panel waits until it is shown, so typing and blips don't run unseen.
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

  // The bottom letterbox bar grows to hold the whole dialogue box, whose height changes with its content.
  measureBox() {
    if (!this.hasBoxTarget || !("ResizeObserver" in window)) return

    this.boxWatcher = new ResizeObserver(([ entry ]) => {
      this.element.style.setProperty("--box-height", `${entry.borderBoxSize?.[0]?.blockSize ?? entry.contentRect.height}px`)
      // Transitions start after the first measurement has painted, or figures slide in from unmeasured positions.
      this.measured ||= requestAnimationFrame(() => requestAnimationFrame(() => this.element.classList.add("scene--measured")))
    })
    this.boxWatcher.observe(this.boxTarget)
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
    if (this.hasCaretTarget && !this.finished && !asking) {
      this.caretTarget.hidden = false
      if (this.refocus || this.byKeyboard) this.caretTarget.focus()
    }
    this.refocus = false
  }

  onSettingsChanged = () => {
    if (this.typing && !enabled(SETTINGS.typing)) this.settle()
    if (!this.ambienceValue) return

    if (chosen(SETTINGS.sound)) {
      if (!this.held) ambience(this.ambienceValue)
    } else {
      silence()
    }
  }

  // Uses the last backdrop set by any prior line up to this index, so jumping straight to the end still lands on the right backdrop.
  // The ambience starts here rather than on connect: a scene opened on a line that holds the video
  // (the sign-in gate, a re-rendered last step) is a stopped train, and stays silent.
  repaintBackdrop() {
    if (!this.hasBackdropTarget) return

    const holdAt = this.latest("holdAt")
    this.held = holdAt !== undefined
    if (this.ambienceValue && !this.held) ambience(this.ambienceValue)

    const seen = this.lineTargets
      .slice(0, this.index + 1)
      .map((line) => line.dataset.background)
      .filter(Boolean)

    this.setBackdrop(seen.at(-1) || this.initialBackground)
    // A backdrop carried over from the previous scene may still be stopped from that scene's hold.
    if (!this.held && this.hasVideoBackdrop && !this.stillness && this.backdropTarget.paused) {
      this.backdropTarget.play()?.catch(() => {})
    }

    const focus = this.latest("focus") || this.initialFocus
    if (focus) this.element.dataset.focus = focus
    else delete this.element.dataset.focus

    if (this.held) this.hold(Number(holdAt))
  }

  latest(key) {
    return this.lineTargets.slice(0, this.index + 1).map((line) => line.dataset[key]).filter(Boolean).at(-1)
  }

  // Safari leaves a video built by a Turbo body swap unpainted; a copy inserted into the live page plays.
  // A permanent backdrop is already such a copy, so it is kept as it is.
  liveBackdrop() {
    if (!this.hasVideoBackdrop || this.backdropTarget.dataset.live) return

    const fresh = this.backdropTarget.cloneNode(true)
    fresh.dataset.live = "true"
    this.backdropTarget.replaceWith(fresh)
  }

  // Reassigning an unchanged src restarts a video backdrop from its first frame.
  setBackdrop(url) {
    if (!url || this.backdropTarget.dataset.url === url) return

    this.backdropTarget.dataset.url = url
    delete this.backdropTarget.dataset.fallback
    delete this.backdropTarget.dataset.retried
    this.backdropTarget.src = url
  }

  // Firefox fails the first request of a video that Turbo built in its detached document; a reload succeeds.
  backdropFailed() {
    const video = this.backdropTarget
    if (!video.dataset.retried) {
      video.dataset.retried = "true"
      video.load()
      return
    }

    const fallback = video.dataset.fallback
    if (!fallback) return

    delete video.dataset.fallback
    video.src = fallback
  }

  get hasVideoBackdrop() {
    return this.hasBackdropTarget && this.backdropTarget.tagName === "VIDEO"
  }

  // Lets the loop run until it next passes the given second, then eases it to a stop from there.
  // Registered even before autoplay has begun: timeupdate simply starts firing once it does.
  hold(at) {
    if (!this.hasVideoBackdrop || this.holding || this.stillness) return

    const video = this.heldVideo = this.backdropTarget
    this.holding = () => {
      if (video.currentTime < at || video.currentTime > at + this.constructor.HOLD_WINDOW) return
      video.removeEventListener("timeupdate", this.holding)
      this.brake(video)
    }
    video.addEventListener("timeupdate", this.holding)
  }

  // A hidden tab runs no animation frames, so a timer pauses the video at the mark regardless.
  brake(video) {
    hush(this.constructor.BRAKE_MS / 1000)
    const started = performance.now()
    const stop = () => {
      cancelAnimationFrame(this.braking)
      clearTimeout(this.stopping)
      video.pause()
    }
    const step = (now) => {
      const progress = Math.min(1, (now - started) / this.constructor.BRAKE_MS)
      if (progress >= 1) return stop()

      video.playbackRate = Math.max(this.constructor.MIN_RATE, (1 - progress) ** 2)
      this.braking = requestAnimationFrame(step)
    }
    this.braking = requestAnimationFrame(step)
    this.stopping = setTimeout(stop, this.constructor.BRAKE_MS)
  }

  // The video may already sit in the next scene (a permanent backdrop), so it is not taken from
  // this scene's targets. One cut off mid-brake stops where it is; the next scene resumes it if unheld.
  release() {
    if (!this.holding) return

    const video = this.heldVideo
    video.removeEventListener("timeupdate", this.holding)
    cancelAnimationFrame(this.braking)
    clearTimeout(this.stopping)
    this.holding = null
    this.heldVideo = null
    if (video.playbackRate < 1) video.pause()
    video.playbackRate = 1
  }

  // The curtain lifts only once the backdrop has a frame to show; a fade over a video still
  // loading reveals nothing. The dialogue box follows once the fade has ended.
  // An intro on the curtain holds it for INTRO_MS first. Clicks do nothing until the dialogue opens.
  reveal() {
    const curtain = this.element.querySelector(".scene__curtain")
    const lifted = (event) => {
      if (event.target !== curtain) return
      curtain.removeEventListener("animationend", lifted)
      this.open()
    }
    curtain?.addEventListener("animationend", lifted)
    // The intro only says that sound is on.
    const intro = curtain?.querySelector(".scene__intro")
    if (intro) intro.hidden = !chosen(SETTINGS.sound)
    const introUntil = intro && !intro.hidden ? performance.now() + this.constructor.INTRO_MS : 0

    const begin = () => {
      clearTimeout(this.loading)
      if (this.skipped || this.element.classList.contains("scene--revealing")) return

      const wait = introUntil - performance.now()
      if (wait > 0) {
        this.loading = setTimeout(begin, wait)
        return
      }

      this.element.classList.add("scene--revealing")
      this.opening = setTimeout(() => this.open(), this.constructor.OPENING_DELAY)
    }

    if (this.hasVideoBackdrop && this.backdropTarget.readyState < HTMLMediaElement.HAVE_CURRENT_DATA) {
      this.backdropTarget.addEventListener("loadeddata", begin, { once: true })
      this.loading = setTimeout(begin, this.constructor.LOAD_PATIENCE)
    } else {
      begin()
    }
  }

  skipOpening() {
    this.skipped = true
    clearTimeout(this.loading)
    this.element.classList.add("scene--skipped")
    this.open()
  }

  open() {
    if (!this.opening) return

    clearTimeout(this.opening)
    this.opening = null
    this.element.classList.remove("scene--waiting")
    if (this.hasCaretTarget) this.caretTarget.hidden = false
    this.paint()
  }

  finish({ focus = true } = {}) {
    this.settle()
    this.finished = true
    this.hurry()
    if (this.hasCaretTarget) this.caretTarget.hidden = true
    if (this.hasChoicesTarget) this.choicesTarget.hidden = true

    const submit = this.picked?.dataset.submit || this.submitValue
    const form = submit && document.getElementById(submit)
    if (form) return form.requestSubmit()

    const panel = this.hasAskTarget ? this.askTarget : this.hasModalTarget ? this.modalTarget : null
    if (!panel) return

    panel.hidden = false
    if (focus) panel.querySelector("input:not([type=hidden]), select, textarea, button, a")?.focus()
  }
}
