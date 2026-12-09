import { Controller } from "@hotwired/stimulus"
import { consumer } from "cable"
import { SETTINGS, SETTINGS_CHANGED, chosen } from "settings"

export default class extends Controller {
  static targets = ["stage", "map", "layer", "count", "emotes"]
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

  connect() {
    this.others = new Map()
    this.onMove = (event) => this.track(event)
    this.onLeave = () => {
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
      connected: () => { if (this.inside) this.send(this.last) },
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
    this.others.forEach(other => other.node?.remove())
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

  start() {
    if (this.inside || this.journalOpen || this.islandOpen || this.staffOff || !this.allowed()) return
    this.inside = true
    this.listen()
    this.element.addEventListener("pointermove", this.onMove)
    this.element.addEventListener("pointerleave", this.onLeave)
    this.element.addEventListener("pointerenter", this.onEnter)
    window.addEventListener("resize", this.onResize)
    window.addEventListener("scroll", this.onResize, { passive: true })
    this.self = this.build({ name: this.nameValue, portrait: this.portraitValue, tone: this.toneValue })
    this.self.classList.add("map-cursor--self")
    this.self.hidden = true
    this.layerTarget.appendChild(this.self)
    this.others.forEach(other => this.show(other))
    this.count()
    this.schedule()
    if (this.pointer) this.track({ clientX: this.pointer.x, clientY: this.pointer.y, pointerType: this.pointer.pointerType })
  }

  stop() {
    if (!this.inside) return
    this.inside = false
    this.element.removeEventListener("pointermove", this.onMove)
    this.element.removeEventListener("pointerleave", this.onLeave)
    this.element.removeEventListener("pointerenter", this.onEnter)
    window.removeEventListener("resize", this.onResize)
    window.removeEventListener("scroll", this.onResize)
    this.settle()
    this.parked = false
    this.subscription?.perform("away")
    this.clear()
    this.box = null
    this.others.forEach(other => { other.node?.remove(); other.node = null })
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
    if (this.self) this.self.hidden = true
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
      <span class="map-cursor__name chip"></span>`
    node.querySelector(".map-cursor__face").src = portrait
    node.querySelector(".map-cursor__name").textContent = name
    return node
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
    if (event.pointerType === "touch") return
    if (!this.stageTarget.contains(event.target) || event.target.closest(".map-trail__popover, .map-trail__node, .fishing-spot, .tbh-spot")) {
      this.self.hidden = true
      return
    }
    const box = this.stageBox()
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
    other.x = message.x
    other.y = message.y
    other.seen = Date.now()
    other.node?.classList.toggle("map-cursor--touch", message.p === "touch")
    if (other.idle) {
      other.idle = false
      other.node?.classList.remove("map-cursor--idle")
      this.count()
    }
    if (this.inside) this.schedule()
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
    other.node?.remove()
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
    if (!this.inside || event.target.closest("input, textarea, select")) return
    const index = Number(event.key) - 1
    if (index >= 0 && index < 5) this.emote(index)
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
    if (!this.reactionsValue || this.journalOpen || this.islandOpen) return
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
      const client = new DOMPoint(other.x * this.mapWidthValue, other.y * this.mapHeightValue).matrixTransform(matrix)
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
