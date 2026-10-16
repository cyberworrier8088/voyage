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
  static EMOTE_COOLDOWN = 600
  static EMOTE_LIFE = 2200

  connect() {
    this.others = new Map()
    this.onMove = (event) => this.track(event)
    this.onLeave = () => { if (this.self) this.self.hidden = true }
    this.onResize = () => { this.box = null; this.schedule() }
    this.onAnyMove = (event) => { this.pointer = { x: event.clientX, y: event.clientY, pointerType: event.pointerType } }
    this.onVisibility = () => document.visibilityState === "hidden" ? this.pause() : this.listen()
    this.onSettingsChanged = () => this.applySetting()
    this.element.addEventListener("pointermove", this.onAnyMove)
    document.addEventListener("visibilitychange", this.onVisibility)
    window.addEventListener(SETTINGS_CHANGED, this.onSettingsChanged)
    this.sweep = setInterval(() => this.expire(), 5000)
    this.applySetting()
  }

  disconnect() {
    this.stop()
    this.element.removeEventListener("pointermove", this.onAnyMove)
    document.removeEventListener("visibilitychange", this.onVisibility)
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
    this.element.toggleAttribute("data-cursors-off", !on)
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
    clearTimeout(this.trailing)
    this.trailing = null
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

  start() {
    if (this.inside || this.journalOpen || !this.allowed()) return
    this.inside = true
    this.listen()
    this.element.addEventListener("pointermove", this.onMove)
    this.element.addEventListener("pointerleave", this.onLeave)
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
    window.removeEventListener("resize", this.onResize)
    window.removeEventListener("scroll", this.onResize)
    clearTimeout(this.trailing)
    this.trailing = null
    this.subscription?.perform("away")
    this.clear()
    this.box = null
    this.others.forEach(other => { other.node?.remove(); other.node = null })
    this.self?.remove()
    this.self = null
    this.last = null
    this.count()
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
    const box = this.stageBox()
    const onStage = event.clientX >= box.left && event.clientX <= box.right &&
      event.clientY >= box.top && event.clientY <= box.bottom
    if (onStage) this.follow(event)
    const point = this.toMap(event.clientX, event.clientY)
    if (!point) return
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
  receive(message) {
    if (message.type === "you") { this.me = message.id; return }
    if (message.type === "roster") return message.cursors.forEach(cursor => this.update(cursor))
    if (message.type === "emote") return this.showEmote(message)
    if (message.id === this.me) return
    if (message.type === "leave") return this.drop(message.id)
    if (message.type === "join" || message.type === "move") this.update(message)
  }

  update(message) {
    let other = this.others.get(message.id)
    if (!other) {
      if (!message.name) return
      other = { name: message.name, portrait: message.portrait, tone: message.tone, node: null }
      this.others.set(message.id, other)
      if (this.inside) this.show(other)
      this.count()
    }
    other.x = message.x
    other.y = message.y
    other.seen = Date.now()
    other.node?.classList.toggle("map-cursor--touch", message.p === "touch")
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
    this.layerTarget.appendChild(other.node)
  }

  drop(id) {
    const other = this.others.get(id)
    if (!other) return
    other.node?.remove()
    this.others.delete(id)
    this.count()
  }

  expire() {
    const cutoff = Date.now() - this.constructor.STALE_AFTER
    this.others.forEach((other, id) => { if (other.seen < cutoff) this.drop(id) })
  }

  emote(event) {
    if (!this.inside || !this.reactionsValue || this.cooling || !this.subscription) return
    const index = Number(event.params?.index ?? event)
    const point = this.last || { x: 0.5, y: 0.5 }
    this.subscription.perform("emote", { index, x: point.x, y: point.y })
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
    if (!this.reactionsValue || this.journalOpen) return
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
    const n = this.inside ? this.others.size : 0
    this.countTarget.hidden = n === 0
    this.countTarget.textContent = n === 1 ? "1 other voyager on the map" : `${n} other voyagers on the map`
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
