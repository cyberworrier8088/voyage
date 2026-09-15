import { Controller } from "@hotwired/stimulus"
import { consumer } from "cable"

export default class extends Controller {
  static targets = ["stage", "map", "layer", "count", "emotes"]
  static values = { name: String, portrait: String, tone: String }
  static SEND_EVERY = 40
  static STALE_AFTER = 30000
  static EMOTE_COOLDOWN = 1500
  static EMOTE_LIFE = 2200

  connect() {
    this.others = new Map()
    this.onMove = (event) => this.track(event)
    this.onLeave = () => { if (this.self) this.self.hidden = true }
    this.onResize = () => this.place()
    this.listen()
  }

  hello() {
    if (this.ready && this.inside) this.subscription?.perform("hello")
  }

  disconnect() {
    this.stop()
    this.subscription?.unsubscribe()
    this.subscription = null
  }

  // Every visit to the home map listens, so reactions on the map show even before you enter it.
  listen() {
    if (this.subscription) return
    this.subscription = consumer().subscriptions.create("MapCursorsChannel", {
      connected: () => { this.ready = true; this.hello() },
      disconnected: () => { this.ready = false },
      received: (message) => this.receive(message)
    })
  }

  start() {
    if (this.inside) return
    this.inside = true
    this.listen()
    this.hello()
    if (this.last) this.send(this.last)
    this.stageTarget.addEventListener("pointermove", this.onMove)
    this.stageTarget.addEventListener("pointerleave", this.onLeave)
    window.addEventListener("resize", this.onResize)
    window.addEventListener("scroll", this.onResize, { passive: true })
    this.sweep = setInterval(() => this.expire(), 5000)
    this.self = this.build({ name: this.nameValue, portrait: this.portraitValue, tone: this.toneValue })
    this.self.classList.add("map-cursor--self")
    this.self.hidden = true
    this.layerTarget.appendChild(this.self)
  }

  stop() {
    if (!this.inside) return
    this.inside = false
    this.stageTarget.removeEventListener("pointermove", this.onMove)
    this.stageTarget.removeEventListener("pointerleave", this.onLeave)
    window.removeEventListener("resize", this.onResize)
    window.removeEventListener("scroll", this.onResize)
    clearInterval(this.sweep)
    this.others.forEach(other => other.node.remove())
    this.others.clear()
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

  track(event) {
    this.follow(event)
    const point = this.toMap(event.clientX, event.clientY)
    if (!point) return
    this.last = { ...point, pointer: event.pointerType === "touch" ? "touch" : "mouse" }
    const now = performance.now()
    if (now - (this.sentAt || 0) < this.constructor.SEND_EVERY) return
    this.sentAt = now
    this.send(this.last)
  }

  follow(event) {
    if (!this.self) return
    if (event.pointerType === "touch") return
    const box = this.stageTarget.getBoundingClientRect()
    this.self.hidden = false
    this.self.style.transform = `translate(${(event.clientX - box.left).toFixed(1)}px, ${(event.clientY - box.top).toFixed(1)}px)`
  }

  send(point) {
    if (!this.subscription || !point) return
    this.subscription.perform("move", point)
  }

  receive(message) {
    if (message.type === "you") { this.me = message.id; return }
    if (message.type === "emote") return this.showEmote(message)
    if (message.id === this.me) return
    if (message.type === "leave") return this.drop(message.id)
    if (message.type === "join") {
      if (this.inside && this.last) setTimeout(() => this.send(this.last), 80 + Math.random() * 120)
      return
    }
    if (message.type !== "move" || !this.inside) return
    const other = this.others.get(message.id) || this.add(message)
    other.x = message.x
    other.y = message.y
    other.seen = Date.now()
    other.node.classList.toggle("map-cursor--touch", message.pointer === "touch")
    this.placeOne(other)
  }

  add(message) {
    const node = this.build(message)
    this.layerTarget.appendChild(node)
    const other = { node, x: 0, y: 0, seen: Date.now() }
    this.others.set(message.id, other)
    this.count()
    return other
  }

  drop(id) {
    const other = this.others.get(id)
    if (!other) return
    other.node.remove()
    this.others.delete(id)
    this.count()
  }

  expire() {
    const cutoff = Date.now() - this.constructor.STALE_AFTER
    this.others.forEach((other, id) => { if (other.seen < cutoff) this.drop(id) })
  }

  emote(event) {
    if (!this.inside || this.cooling || !this.subscription) return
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
    const bubble = document.createElement("span")
    bubble.className = "map-emote"
    bubble.textContent = message.emote
    const holder = message.id === this.me ? this.self : this.others.get(message.id)?.node
    if (this.inside && holder) {
      holder.appendChild(bubble)
    } else {
      const client = this.toClient(message.x, message.y)
      if (!client) return
      const box = this.stageTarget.getBoundingClientRect()
      bubble.classList.add("map-emote--ambient")
      bubble.style.transform = `translate(${(client.x - box.left).toFixed(1)}px, ${(client.y - box.top).toFixed(1)}px)`
      this.layerTarget.appendChild(bubble)
    }
    setTimeout(() => bubble.remove(), this.constructor.EMOTE_LIFE)
  }

  count() {
    if (!this.hasCountTarget) return
    const n = this.others.size
    this.countTarget.hidden = n === 0
    this.countTarget.textContent = n === 1 ? "1 other voyager on the map" : `${n} other voyagers on the map`
  }

  place() {
    this.others.forEach(other => this.placeOne(other))
  }

  placeOne(other) {
    const client = this.toClient(other.x, other.y)
    if (!client) return
    const box = this.stageTarget.getBoundingClientRect()
    other.node.style.transform = `translate(${(client.x - box.left).toFixed(1)}px, ${(client.y - box.top).toFixed(1)}px)`
  }

  toMap(clientX, clientY) {
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return null
    const point = new DOMPoint(clientX, clientY).matrixTransform(matrix.inverse())
    const box = this.mapTarget.viewBox.baseVal
    const x = (point.x - box.x) / box.width
    const y = (point.y - box.y) / box.height
    if (x < 0 || x > 1 || y < 0 || y > 1) return null
    return { x: Number(x.toFixed(4)), y: Number(y.toFixed(4)) }
  }

  toClient(x, y) {
    const matrix = this.mapTarget.getScreenCTM()
    if (!matrix) return null
    const box = this.mapTarget.viewBox.baseVal
    return new DOMPoint(box.x + x * box.width, box.y + y * box.height).matrixTransform(matrix)
  }
}
