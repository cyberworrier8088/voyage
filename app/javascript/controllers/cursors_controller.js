import { Controller } from "@hotwired/stimulus"
import { consumer } from "cable"
import { SETTINGS, SETTINGS_CHANGED, chosen, reducedMotion } from "settings"
import { PerfectCursor } from "perfect-cursors"

export default class extends Controller {
  static targets = ["stage", "map", "layer", "count", "emotes", "hint", "dock", "dockInput"]
  static values = {
    name: String, portrait: String, tone: String,
    always: Boolean, reactions: { type: Boolean, default: true },
    mapWidth: { type: Number, default: 1600 }, mapHeight: { type: Number, default: 1200 }
  }
  static SEND_EVERY = 100
  static STALE_AFTER = 30000
  static IDLE_AFTER = 8000
  static LEAVE_AFTER = 3000
  static EMOTE_COOLDOWN = 600
  static EMOTE_LIFE = 2200
  static MAX_OTHERS = 100
  static CHAT_LIFE = 5000
  static CHAT_MAX = 60
  static TOUCH_HOLD = 300

  connect() {
    this.others = new Map()
    this.chatTimers = new Map()
    this.onMove = (event) => this.move(event)
    this.onDown = (event) => this.touchStart(event)
    this.onUp = (event) => this.touchEnd(event)
    // The map stays scrollable and zoomable, so a held touch blocks the scroll itself.
    this.onTouchMove = (event) => { if (this.touch && event.cancelable) event.preventDefault() }
    this.onContextMenu = (event) => { if (this.touch || this.pendingTouch) event.preventDefault() }
    this.onMapClick = (event) => {
      if (!this.touchDragged || event.detail === 0 || !this.mapTarget.contains(event.target)) return
      this.touchDragged = false
      event.preventDefault()
      event.stopPropagation()
    }
    this.onLeave = (event) => {
      if (event.pointerType === "touch") return
      // Typing with the pointer outside the window is still being here.
      if (this.composer) return
      if (this.self) this.self.hidden = true
      this.leaving ||= setTimeout(() => this.away(), this.constructor.LEAVE_AFTER)
    }
    this.onEnter = () => this.back()
    this.onBlur = () => this.away()
    this.onFocus = () => this.back()
    this.onResize = () => { this.box = null; this.schedule() }
    this.onAnyMove = (event) => { this.pointer = { x: event.clientX, y: event.clientY, pointerType: event.pointerType } }
    this.onVisibility = () => document.visibilityState === "hidden" ? this.pause() : this.listen()
    this.onSettingsChanged = () => this.applySetting()
    this.onComposerInput = (event) => this.typed(event)
    this.onComposerKey = (event) => this.composerKey(event)
    this.onComposerBlur = () => { if (this.composer && !this.composerInput.value.trim()) this.closeComposer(true) }
    this.onViewport = () => this.placeDock()
    this.element.addEventListener("pointermove", this.onAnyMove)
    document.addEventListener("visibilitychange", this.onVisibility)
    window.addEventListener("blur", this.onBlur)
    window.addEventListener("focus", this.onFocus)
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    this.sweep = setInterval(() => this.expire(), 5000)
    this.applySetting()
  }

  disconnect() {
    this.stop()
    this.element.removeEventListener("pointermove", this.onAnyMove)
    document.removeEventListener("visibilitychange", this.onVisibility)
    window.removeEventListener("blur", this.onBlur)
    window.removeEventListener("focus", this.onFocus)
    window.removeEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    clearInterval(this.sweep)
    this.pause()
  }

  allowed() {
    return chosen(SETTINGS.cursors)
  }

  // Switching the setting off drops the room at once; on rejoins where the page was.
  applySetting() {
    const on = this.allowed()
    this.element.toggleAttribute("data-cursors-off", !on || Boolean(this.staffOff))
    this.applyChatSetting()
    if (!on) {
      this.stop()
      this.pause()
      return
    }
    if (document.visibilityState !== "hidden") this.listen()
    if (this.alwaysValue || this.element.dataset.exploreDepth) this.start()
  }

  // Every visit to the home map listens, so reactions on the map show even before you enter it.
  listen() {
    if (this.subscription || !this.allowed()) return
    this.subscription = consumer().subscriptions.create("MapCursorsChannel", {
      // Each (re)subscription is a new id on the server, so the old list is dropped and our cursor re-sent.
      connected: () => {
        if (!this.inside) return
        this.send(this.last)
        this.resendDraft()
      },
      disconnected: () => this.forget(),
      received: (message) => this.receive(message)
    })
  }

  // A hidden tab stops receiving the room's moves; the server sees it leave.
  pause() {
    this.settle()
    this.subscription?.unsubscribe()
    this.subscription = null
    this.forget()
  }

  forget() {
    this.others.forEach(other => {
      this.unshow(other)
      other.path?.dispose()
    })
    this.others.clear()
    this.count()
  }

  journal({ detail: { open } }) {
    this.journalOpen = open
    if (open) this.stop()
    else if (this.alwaysValue || this.element.dataset.exploreDepth) this.start()
  }

  // Cursors are placed on the flat map, which the 3D island view covers.
  island({ detail: { open } }) {
    this.islandOpen = open
    if (open) this.stop()
    else if (this.alwaysValue || this.element.dataset.exploreDepth) this.start()
  }

  // A busy room restyles the page often enough to drop frames from the fishing reel.
  reel({ detail: { open } }) {
    this.reelOpen = open
    if (open) this.stop()
    else if (this.alwaysValue || this.element.dataset.exploreDepth) this.start()
  }

  start() {
    if (this.inside || this.journalOpen || this.islandOpen || this.reelOpen || this.staffOff || !this.allowed()) return
    this.inside = true
    this.listen()
    this.element.addEventListener("pointermove", this.onMove)
    this.stageTarget.addEventListener("pointerdown", this.onDown)
    this.stageTarget.addEventListener("pointerup", this.onUp)
    this.stageTarget.addEventListener("pointercancel", this.onUp)
    this.stageTarget.addEventListener("click", this.onMapClick, true)
    this.stageTarget.addEventListener("touchmove", this.onTouchMove, { passive: false })
    this.stageTarget.addEventListener("contextmenu", this.onContextMenu)
    this.element.addEventListener("pointerleave", this.onLeave)
    this.element.addEventListener("pointerenter", this.onEnter)
    window.addEventListener("resize", this.onResize)
    window.addEventListener("scroll", this.onResize, { passive: true })
    this.self = this.build({ name: this.nameValue, portrait: this.portraitValue, tone: this.toneValue })
    this.self.classList.add("map-cursor--self")
    this.self.hidden = true
    this.layerTarget.appendChild(this.self)
    if (this.hasHintTarget) this.hintTarget.hidden = false
    this.others.forEach(other => this.show(other))
    this.count()
    this.schedule()
    if (this.pointer) this.track({ clientX: this.pointer.x, clientY: this.pointer.y, pointerType: this.pointer.pointerType })
  }

  stop() {
    if (!this.inside) return
    this.inside = false
    this.element.removeEventListener("pointermove", this.onMove)
    this.stageTarget.removeEventListener("pointerdown", this.onDown)
    this.stageTarget.removeEventListener("pointerup", this.onUp)
    this.stageTarget.removeEventListener("pointercancel", this.onUp)
    this.stageTarget.removeEventListener("click", this.onMapClick, true)
    this.stageTarget.removeEventListener("touchmove", this.onTouchMove, { passive: false })
    this.stageTarget.removeEventListener("contextmenu", this.onContextMenu)
    this.cancelHold()
    if (this.touchFrame) cancelAnimationFrame(this.touchFrame)
    this.touchFrame = null
    this.touch = null
    this.touchMove = null
    this.touchDragged = false
    this.element.removeEventListener("pointerleave", this.onLeave)
    this.element.removeEventListener("pointerenter", this.onEnter)
    window.removeEventListener("resize", this.onResize)
    window.removeEventListener("scroll", this.onResize)
    this.settle()
    this.closeComposer(false)
    this.closeDock(false)
    this.cancelDraft()
    this.drafting = false
    this.parked = false
    this.subscription?.perform("away")
    this.clear()
    this.box = null
    if (this.hasHintTarget) this.hintTarget.hidden = true
    this.others.forEach(other => this.unshow(other))
    this.chatTimers.forEach(timer => clearTimeout(timer))
    this.chatTimers.clear()
    this.ambient?.remove()
    this.ambient = null
    this.self?.remove()
    this.self = null
    this.last = null
    this.count()
  }

  settle() {
    clearTimeout(this.trailing)
    clearTimeout(this.leaving)
    this.trailing = this.leaving = null
  }

  // Window focus lost, or the pointer in browser chrome for a few seconds: others stop seeing a
  // cursor that is not about to move. The room is still listened to.
  away() {
    this.settle()
    if (!this.inside || this.parked) return
    this.parked = true
    if (this.self && !this.composer) this.self.hidden = true
    this.subscription?.perform("away")
  }

  back() {
    clearTimeout(this.leaving)
    this.leaving = null
    if (!this.parked) return
    this.parked = false
    if (this.pointer && this.onStage(this.pointer.x, this.pointer.y)) this.send(this.last)
  }

  onStage(clientX, clientY) {
    const box = this.stageBox()
    return clientX >= box.left && clientX <= box.right && clientY >= box.top && clientY <= box.bottom
  }

  build({ name, portrait, tone }) {
    const node = document.createElement("div")
    node.className = `map-cursor map-cursor--${tone}`
    node.innerHTML = `<svg class="map-cursor__arrow" viewBox="0 0 24 24" aria-hidden="true">
        <path d="M4 3l7.5 17 2.2-6.8L20.5 11z"/></svg>
      <img class="map-cursor__face" alt="">
      <span class="map-cursor__column"><span class="map-cursor__name chip"></span></span>`
    node.querySelector(".map-cursor__face").src = portrait
    node.querySelector(".map-cursor__name").textContent = name
    return node
  }

  touchStart(event) {
    if (!event.isPrimary) return
    this.touchDragged = false
    if (event.pointerType !== "touch" || !this.mapTarget.contains(event.target)) return
    const start = { id: event.pointerId, x: event.clientX, y: event.clientY }
    this.pendingTouch = start
    this.holdTimer = setTimeout(() => {
      this.pendingTouch = null
      this.touch = start
      this.touchDragged = true
      this.track({ clientX: start.x, clientY: start.y, pointerType: "touch", target: event.target })
    }, this.constructor.TOUCH_HOLD)
  }

  cancelHold() {
    clearTimeout(this.holdTimer)
    this.holdTimer = null
    this.pendingTouch = null
  }

  move(event) {
    if (event.pointerType !== "touch") return this.track(event)
    if (event.pointerId === this.pendingTouch?.id) {
      if (Math.hypot(event.clientX - this.pendingTouch.x, event.clientY - this.pendingTouch.y) > 8) this.cancelHold()
      return
    }
    if (event.pointerId !== this.touch?.id) return
    if (Math.hypot(event.clientX - this.touch.x, event.clientY - this.touch.y) > 8) this.touchDragged = true
    this.touchMove = event
    if (this.touchFrame) return
    this.touchFrame = requestAnimationFrame(() => {
      this.touchFrame = null
      if (this.touchMove) this.track(this.touchMove)
      this.touchMove = null
    })
  }

  touchEnd(event) {
    if (event.pointerId === this.pendingTouch?.id) this.cancelHold()
    if (event.pointerId !== this.touch?.id) return
    if (this.touchFrame) cancelAnimationFrame(this.touchFrame)
    this.touchFrame = null
    if (this.touchMove) this.track(this.touchMove)
    this.touchMove = null
    if (this.trailing) this.flush()
    this.touch = null
    if (this.self && event.type === "pointercancel") this.self.hidden = true
    if (event.type === "pointercancel") this.touchDragged = false
  }

  // Off the map but still on the page (the reaction strip, the leave key) the cursor stays where
  // it was, so a reaction fired from the strip still plays beside it.
  track(event) {
    this.box = null
    if (this.onStage(event.clientX, event.clientY)) this.follow(event)
    const point = this.toMap(event.clientX, event.clientY)
    if (!point) return
    this.parked = false
    this.last = { ...point, pointer: event.pointerType === "touch" ? "touch" : "mouse" }
    const wait = this.constructor.SEND_EVERY - (performance.now() - (this.sentAt || 0))
    if (wait <= 0) return this.flush()
    // The last position before the pointer stops is sent too, or others would see it short of where it rests.
    this.trailing ||= setTimeout(() => this.flush(), wait)
  }

  flush() {
    clearTimeout(this.trailing)
    this.trailing = null
    this.sentAt = performance.now()
    this.send(this.last)
  }

  follow(event) {
    if (!this.self) return
    if (event.pointerType === "touch") {
      if (!this.touch) return
    } else if (this.composer) {
      if (!this.stageTarget.contains(event.target)) return
    } else if (!this.stageTarget.contains(event.target) ||
               event.target.closest(".map-trail__popover, .map-trail__node, .fishing-spot, .tbh-spot")) {
      this.self.hidden = true
      return
    }
    const box = this.stageBox()
    this.self.classList.toggle("map-cursor--touch", event.pointerType === "touch")
    this.self.hidden = false
    this.self.style.transform = `translate(${(event.clientX - box.left).toFixed(1)}px, ${(event.clientY - box.top).toFixed(1)}px)`
  }

  stageBox() {
    return this.box ||= this.stageTarget.getBoundingClientRect()
  }

  send(point) {
    if (!this.subscription || !point) return
    this.subscription.perform("move", point)
  }

  // A join or the roster carries who a cursor is; a move carries only its id and position.
  // Staff can switch cursors off for everyone. A new subscription hears "off" before its roster if
  // they still are, so a roster with no "off" before it means they were switched back on meanwhile.
  receive(message) {
    if (message.type === "you") { this.me = message.id; this.heardOff = false; return }
    if (message.type === "off") { this.heardOff = true; return this.switchedByStaff(true) }
    if (message.type === "on") return this.switchedByStaff(false)
    if (message.type === "roster" && !this.heardOff) this.switchedByStaff(false)
    if (this.staffOff) return
    if (message.type === "roster") return message.cursors.forEach(cursor => this.update(cursor))
    if (message.type === "emote") return this.showEmote(message)
    if (message.type === "moves") return message.cursors.forEach(cursor => { if (cursor.id !== this.me) this.update(cursor) })
    if (message.id === this.me) return
    if (message.type === "draft") return this.showDraft(message)
    if (message.type === "clear") return this.clearDraft(message.id)
    if (message.type === "leave") return this.drop(message.id)
    if (message.type === "join" || message.type === "move") this.update(message)
  }

  // The subscription stays open while off, so switching back on reaches this page.
  switchedByStaff(off) {
    if (Boolean(this.staffOff) === off) return
    this.staffOff = off
    if (!off) return this.applySetting()
    this.stop()
    this.forget()
    this.element.toggleAttribute("data-cursors-off", true)
  }

  update(message) {
    let other = this.others.get(message.id)
    if (!other) {
      if (!message.name || this.others.size >= this.constructor.MAX_OTHERS) return
      other = { name: message.name, portrait: message.portrait, tone: message.tone, node: null }
      this.others.set(message.id, other)
      if (this.inside) this.show(other)
      this.count()
    }
    // Points are in map units because PerfectCursor treats a move under 4 units as a stop.
    const x = message.x * this.mapWidthValue
    const y = message.y * this.mapHeightValue
    if (reducedMotion()) {
      other.x = x
      other.y = y
      if (this.inside) this.schedule()
    } else {
      // dispose() leaves a running animation going, so a dropped cursor must not schedule.
      other.path ||= new PerfectCursor(([ px, py ]) => {
        other.x = px
        other.y = py
        if (other.node) this.schedule()
      })
      other.path.addPoint([ x, y ])
    }
    other.seen = Date.now()
    other.node?.classList.toggle("map-cursor--touch", message.p === "touch")
    if (other.idle) {
      other.idle = false
      other.node?.classList.remove("map-cursor--idle")
      this.count()
    }
  }

  // Positions are written once per frame, however many messages arrived, from one layout read.
  schedule() {
    if (this.frame) return
    this.frame = requestAnimationFrame(() => {
      this.frame = null
      this.place()
    })
  }

  show(other) {
    other.node = this.build(other)
    other.node.classList.toggle("map-cursor--idle", Boolean(other.idle))
    this.layerTarget.appendChild(other.node)
  }

  drop(id) {
    const other = this.others.get(id)
    if (!other) return
    this.unshow(other)
    other.path?.dispose()
    this.others.delete(id)
    this.count()
  }

  // A cursor quiet for a while dims and leaves the count; one quiet much longer is dropped.
  expire() {
    const now = Date.now()
    let changed = false
    this.others.forEach((other, id) => {
      if (other.seen < now - this.constructor.STALE_AFTER) return this.drop(id)
      const idle = other.seen < now - this.constructor.IDLE_AFTER
      if (idle === Boolean(other.idle)) return
      other.idle = idle
      other.node?.classList.toggle("map-cursor--idle", idle)
      changed = true
    })
    if (changed) this.count()
  }

  emote(event) {
    if (!this.inside || !this.reactionsValue || this.cooling || !this.subscription || !this.last) return
    const index = Number(event.params?.index ?? event)
    this.subscription.perform("emote", { index, x: this.last.x, y: this.last.y })
    this.cool()
  }

  key(event) {
    if (!this.inside || event.target.closest("input, textarea, select, [contenteditable]")) return
    if (event.key === "t" || event.key === "T") return this.chatKey(event)
    if (this.composer) return
    const index = Number(event.key) - 1
    if (index >= 0 && index < 5) this.emote(index)
  }

  // T opens the composer only with the pointer over the map, so a dialog, menu or the tour that
  // holds focus keeps the key.
  chatKey(event) {
    if (event.ctrlKey || event.metaKey || event.altKey || event.repeat || !this.chatAllowed() || !this.self) return
    if (!this.pointer || this.pointer.pointerType === "touch" || !this.onStage(this.pointer.x, this.pointer.y)) return
    if (event.target.closest?.("dialog, [role=dialog], [role=alertdialog], [role=menu], [role=listbox], .tour")) return
    event.preventDefault()
    this.openComposer()
  }

  chatAllowed() {
    return chosen(SETTINGS.chat)
  }

  applyChatSetting() {
    const on = this.chatAllowed()
    this.element.toggleAttribute("data-chat-off", !on)
    if (on) return
    this.closeComposer(true)
    this.closeDock(true)
    this.others.forEach(other => { if (other.node) this.unsay(other.node, true) })
    if (this.self) this.unsay(this.self, true)
    if (this.ambient) this.unsay(this.ambient, true)
  }

  chat() {
    if (!this.inside || !this.chatAllowed()) return
    if (window.matchMedia?.("(pointer: coarse)").matches) this.openDock()
    else this.openComposer()
  }

  openComposer() {
    if (!this.self || !this.chatAllowed()) return
    this.closeDock(true)
    if (!this.composer) {
      this.placeSelf(true)
      this.unsay(this.self, true)
      const bubble = this.bubble(this.self, "compose", "")
      const input = document.createElement("input")
      input.type = "text"
      input.className = "map-chat__input"
      input.placeholder = "Say something"
      input.autocomplete = "off"
      input.setAttribute("aria-label", "Chat message")
      input.setAttribute("enterkeyhint", "send")
      const count = document.createElement("span")
      count.className = "map-chat__count"
      bubble.append(input, count)
      input.addEventListener("input", this.onComposerInput)
      input.addEventListener("compositionend", this.onComposerInput)
      input.addEventListener("keydown", this.onComposerKey)
      input.addEventListener("keyup", this.stopKey)
      input.addEventListener("blur", this.onComposerBlur)
      this.composer = bubble
      this.composerInput = input
      this.composerCount = count
      // The cursor layer is hidden from screen readers, which would hide the focused field too.
      this.layerTarget.removeAttribute("aria-hidden")
      if (this.hasHintTarget) this.hintTarget.classList.add("is-faded")
    }
    this.composerInput.focus({ preventScroll: true })
  }

  // Removing the focused input fires its blur, so the fields are cleared first.
  closeComposer(cancel) {
    if (!this.composer) return
    const bubble = this.composer
    this.composer = this.composerInput = this.composerCount = null
    if (cancel) this.finishDraft(false)
    bubble.remove()
    this.layerTarget.setAttribute("aria-hidden", "true")
    if (this.hasHintTarget) this.hintTarget.classList.remove("is-faded")
  }

  composerKey(event) {
    event.stopPropagation()
    if (event.isComposing) return
    if (event.key === "Escape") {
      event.preventDefault()
      this.closeComposer(true)
    } else if (event.key === "Enter") {
      event.preventDefault()
      const text = this.composerInput.value.trim()
      if (!text) return
      this.finishDraft(true)
      this.closeComposer(false)
      this.say(this.self, text)
    }
  }

  stopKey = (event) => event.stopPropagation()

  typed(event) {
    if (event.isComposing) return
    const input = event.currentTarget
    this.limit(input)
    if (input === this.composerInput) {
      const left = this.constructor.CHAT_MAX - [ ...input.value ].length
      this.composerCount.textContent = left <= 15 ? String(left) : ""
    }
    this.queueDraft(input.value)
  }

  // Counted in code points, like String#length on the server, so an emoji counts once.
  limit(input) {
    const chars = [ ...input.value ]
    if (chars.length > this.constructor.CHAT_MAX) input.value = chars.slice(0, this.constructor.CHAT_MAX).join("")
  }

  // Without a cursor on the server a draft is dropped, so a member who never moved over the map
  // is placed at the middle of the stage.
  placeSelf(show) {
    const box = this.stageBox()
    const client = (this.last && this.toClient(this.last.x, this.last.y)) || { x: box.left + box.width / 2, y: box.top + box.height / 2 }
    if (!this.last) {
      const point = this.toMap(client.x, client.y)
      if (point) {
        this.last = { ...point, pointer: window.matchMedia?.("(pointer: coarse)").matches ? "touch" : "mouse" }
        this.send(this.last)
      }
    }
    if (!show || !this.self?.hidden) return
    this.self.hidden = false
    this.self.style.transform = `translate(${(client.x - box.left).toFixed(1)}px, ${(client.y - box.top).toFixed(1)}px)`
  }

  // Drafts share the cursor's 100 ms rate. The last text before typing stops is always sent, so
  // others never see a bubble a few letters short.
  queueDraft(text) {
    if (this.doneAfter) this.sendDraft()
    this.drafting = true
    this.draftText = text
    const wait = this.constructor.SEND_EVERY - (performance.now() - (this.draftAt || 0))
    if (wait <= 0) return this.sendDraft()
    this.draftTimer ||= setTimeout(() => this.sendDraft(), wait)
  }

  sendDraft() {
    clearTimeout(this.draftTimer)
    this.draftTimer = null
    this.draftAt = performance.now()
    this.subscription?.perform("draft", { text: this.draftText })
    if (!this.doneAfter) return
    this.subscription?.perform("done", this.doneAfter)
    this.doneAfter = null
  }

  // A draft sent sooner than the rate allows is dropped by the server, so Enter waits for a pending
  // draft and ends the bubble right after it.
  finishDraft(keep) {
    if (!this.drafting) return
    this.drafting = false
    if (keep && this.draftTimer) {
      this.doneAfter = { keep: true }
      return
    }
    this.cancelDraft()
    this.subscription?.perform("done", keep ? { keep: true } : {})
  }

  cancelDraft() {
    clearTimeout(this.draftTimer)
    this.draftTimer = null
    this.doneAfter = null
  }

  resendDraft() {
    const field = this.composerInput || (this.hasDockTarget && !this.dockTarget.hidden ? this.dockInputTarget : null)
    if (!field?.value) return
    this.draftAt = 0
    this.queueDraft(field.value)
  }

  // Typing counts as activity, or a member who types without moving would go idle and be dropped.
  showDraft(message) {
    const other = this.others.get(message.id)
    if (!other) return
    other.seen = Date.now()
    if (other.idle) {
      other.idle = false
      other.node?.classList.remove("map-cursor--idle")
      this.count()
    }
    if (!other.node || !this.chatAllowed()) return
    if (message.text) this.say(other.node, message.text)
    else this.unsay(other.node, true)
  }

  clearDraft(id) {
    const node = this.others.get(id)?.node
    if (node) this.unsay(node, true)
  }

  bubble(node, kind, text) {
    const holder = node.querySelector(".map-cursor__column") || node
    let bubble = holder.querySelector(".map-chat")
    if (!bubble) {
      bubble = document.createElement("span")
      holder.appendChild(bubble)
    }
    bubble.className = `map-chat map-chat--${kind}`
    bubble.textContent = text
    return bubble
  }

  say(node, text) {
    this.bubble(node, "said", text)
    clearTimeout(this.chatTimers.get(node))
    this.chatTimers.set(node, setTimeout(() => this.unsay(node, false), this.constructor.CHAT_LIFE))
  }

  unsay(node, now) {
    clearTimeout(this.chatTimers.get(node))
    this.chatTimers.delete(node)
    const bubble = node.querySelector(".map-chat")
    const remove = () => {
      bubble?.remove()
      if (node === this.ambient) {
        node.remove()
        this.ambient = null
      }
    }
    if (now || !bubble || bubble.getClientRects().length === 0) return remove()
    bubble.classList.add("is-leaving")
    bubble.addEventListener("animationend", (event) => {
      if (event.animationName === "map-chat-out" && bubble.classList.contains("is-leaving")) remove()
    })
  }

  unshow(other) {
    if (!other.node) return
    this.unsay(other.node, true)
    other.node.remove()
    other.node = null
  }

  openDock() {
    if (!this.hasDockTarget) return
    this.closeComposer(true)
    this.placeSelf(false)
    if (this.dockTarget.hidden) {
      this.dockTarget.hidden = false
      window.visualViewport?.addEventListener("resize", this.onViewport)
      window.visualViewport?.addEventListener("scroll", this.onViewport)
      this.placeDock()
    }
    this.dockInputTarget.focus()
  }

  closeDock(cancel) {
    if (!this.hasDockTarget || this.dockTarget.hidden) return
    this.dockTarget.hidden = true
    this.dockInputTarget.value = ""
    window.visualViewport?.removeEventListener("resize", this.onViewport)
    window.visualViewport?.removeEventListener("scroll", this.onViewport)
    if (cancel) this.finishDraft(false)
  }

  // A fixed element sits on the layout viewport, which a phone keyboard covers without resizing.
  placeDock() {
    const view = window.visualViewport
    const covered = view ? Math.max(0, window.innerHeight - view.height - view.offsetTop) : 0
    this.dockTarget.style.setProperty("--map-chat-keyboard", `${covered.toFixed(0)}px`)
  }

  dockInput(event) {
    this.typed(event)
  }

  dockKey(event) {
    event.stopPropagation()
    if (event.key !== "Escape" || event.isComposing) return
    event.preventDefault()
    this.closeDock(true)
  }

  dockBlur() {
    if (!this.dockTarget.hidden && !this.dockInputTarget.value.trim()) this.closeDock(true)
  }

  // A touch pointer has no self node on the map, so the sent text shows where the member last tapped.
  dockSend(event) {
    event.preventDefault()
    const text = this.dockInputTarget.value.trim()
    if (!text) return
    this.finishDraft(true)
    this.closeDock(false)
    this.dockInputTarget.blur()
    this.sayAt(text)
  }

  sayAt(text) {
    const client = this.last && this.toClient(this.last.x, this.last.y)
    if (!client || !this.inside) return
    const box = this.stageBox()
    if (this.ambient) this.unsay(this.ambient, true)
    const node = document.createElement("div")
    node.className = `map-chat-ambient map-cursor--${this.toneValue}`
    node.style.transform = `translate(${(client.x - box.left).toFixed(1)}px, ${(client.y - box.top).toFixed(1)}px)`
    this.layerTarget.appendChild(node)
    this.ambient = node
    this.say(node, text)
  }

  cool() {
    this.cooling = true
    if (this.hasEmotesTarget) this.emotesTarget.classList.add("is-cooling")
    setTimeout(() => {
      this.cooling = false
      if (this.hasEmotesTarget) this.emotesTarget.classList.remove("is-cooling")
    }, this.constructor.EMOTE_COOLDOWN)
  }

  showEmote(message) {
    if (!this.reactionsValue || this.journalOpen || this.islandOpen || this.reelOpen) return
    const bubble = document.createElement("span")
    bubble.className = "map-emote"
    const image = document.createElement("img")
    image.src = message.emote
    image.alt = message.label || ""
    bubble.appendChild(image)
    const holder = message.id === this.me ? this.self : this.others.get(message.id)?.node
    if (this.inside && holder && !holder.hidden) {
      holder.appendChild(bubble)
    } else {
      const client = this.toClient(message.x, message.y)
      if (!client) return
      const box = this.stageBox()
      bubble.classList.add("map-emote--ambient")
      bubble.style.transform = `translate(${(client.x - box.left).toFixed(1)}px, ${(client.y - box.top).toFixed(1)}px)`
      this.layerTarget.appendChild(bubble)
    }
    setTimeout(() => bubble.remove(), this.constructor.EMOTE_LIFE)
  }

  count() {
    if (!this.hasCountTarget) return
    const n = this.inside ? [ ...this.others.values() ].filter(other => !other.idle).length : 0
    this.countTarget.hidden = n === 0
    this.countTarget.textContent = n === 1 ? "1 other voyager" : `${n} other voyagers`
  }

  place() {
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return
    this.box = this.stageTarget.getBoundingClientRect()
    const box = this.box
    this.others.forEach(other => {
      if (!other.node) return
      const client = new DOMPoint(other.x, other.y).matrixTransform(matrix)
      other.node.style.transform = `translate(${(client.x - box.left).toFixed(1)}px, ${(client.y - box.top).toFixed(1)}px)`
    })
  }

  toMap(clientX, clientY) {
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return null
    const point = new DOMPoint(clientX, clientY).matrixTransform(matrix.inverse())
    const x = point.x / this.mapWidthValue
    const y = point.y / this.mapHeightValue
    if (x < 0 || x > 1 || y < 0 || y > 1) return null
    return { x: Number(x.toFixed(4)), y: Number(y.toFixed(4)) }
  }

  toClient(x, y) {
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return null
    return new DOMPoint(x * this.mapWidthValue, y * this.mapHeightValue).matrixTransform(matrix)
  }

  clear() {
    if (this.frame) cancelAnimationFrame(this.frame)
    this.frame = null
  }
}
