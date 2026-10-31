import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

const DRAG_THRESHOLD = 4
const KEY_ROTATE_STEP = 15
const KEY_MOVE_STEP = 0.02
// Removing a sticker re-renders the guestbook; this keeps it unlocked on the same page.
let unlockedPath = null

export default class extends Controller {
  static targets = ["page", "sticker", "form", "kind", "x", "y", "rotation"]
  static values = {
    tiltMin: { type: Number, default: -12 },
    tiltMax: { type: Number, default: 12 },
    margin: { type: Number, default: 0.08 }
  }

  disconnect() {
    this.dragImage?.remove()
  }

  connect() {
    if (unlockedPath === location.pathname && this.locked) this.setLocked(false)
  }

  toggleLock() {
    this.setLocked(!this.locked)
  }

  setLocked(locked) {
    this.element.classList.toggle("is-locked", locked)
    this.element.querySelector(".guestbook__lock")?.setAttribute("aria-pressed", String(!locked))
    unlockedPath = locked ? null : location.pathname
  }

  get locked() {
    return this.element.classList.contains("is-locked")
  }

  dragFromTray(event) {
    const source = event.currentTarget
    // Chrome still fires pointerdown on a disabled button, so a double-click would place the sticker twice.
    if (event.button !== 0 || !event.isPrimary || !this.hasFormTarget || source.disabled) return
    event.preventDefault()

    const start = { x: event.clientX, y: event.clientY }
    const tilt = this.randomTilt()
    let pageBox = null

    this.track(source, event.pointerId, {
      move: (e) => {
        if (!pageBox) {
          if (Math.hypot(e.clientX - start.x, e.clientY - start.y) < DRAG_THRESHOLD) return
          pageBox = this.pageTarget.getBoundingClientRect()
          this.showDragImage(source, tilt)
        }
        this.moveDragImage(e, pageBox)
      },
      end: (e, cancelled) => {
        const spot = pageBox && !cancelled ? this.spotOn(e, pageBox) : null
        this.hideDragImage(source)
        if (!pageBox && !cancelled) return this.submit(source, this.randomSpot(), tilt)
        if (spot) this.submit(source, spot, tilt)
      }
    })
  }

  // Enter or Space on a tray sticker.
  placeFromKeyboard(event) {
    if (event.detail !== 0 || !this.hasFormTarget) return
    this.submit(event.currentTarget, this.randomSpot(), this.randomTilt())
  }

  drag(event) {
    if (event.button !== 0 || !event.isPrimary || this.locked || event.target.closest(".guestbook__remove")) return
    event.preventDefault()
    this.swallowNextClick = false

    const sticker = event.currentTarget
    const start = { x: event.clientX, y: event.clientY }
    const from = { x: parseFloat(sticker.style.getPropertyValue("--x")), y: parseFloat(sticker.style.getPropertyValue("--y")) }
    let pageBox = null

    this.track(sticker, event.pointerId, {
      move: (e) => {
        if (!pageBox) {
          if (Math.hypot(e.clientX - start.x, e.clientY - start.y) < DRAG_THRESHOLD) return
          pageBox = this.pageTarget.getBoundingClientRect()
          this.bringToFront(sticker)
          sticker.classList.add("is-dragging")
        }
        sticker.style.setProperty("--x", this.clamp(from.x + (e.clientX - start.x) / pageBox.width).toFixed(4))
        sticker.style.setProperty("--y", this.clamp(from.y + (e.clientY - start.y) / pageBox.height).toFixed(4))
      },
      end: (_e, cancelled) => {
        sticker.classList.remove("is-dragging")
        if (!pageBox) return

        this.swallowNextClick = true
        if (cancelled) return this.restore(sticker, from)

        this.press(sticker)
        this.save(sticker, from)
      }
    })
  }

  rotate(event) {
    if (event.button !== 0 || !event.isPrimary) return
    event.preventDefault()
    event.stopPropagation()

    const sticker = event.currentTarget.closest(".guestbook__sticker")
    const before = this.tiltOf(sticker)
    const box = sticker.getBoundingClientRect()
    const centre = { x: box.left + box.width / 2, y: box.top + box.height / 2 }
    const angleAt = (e) => (Math.atan2(e.clientY - centre.y, e.clientX - centre.x) * 180) / Math.PI
    const origin = angleAt(event)
    this.bringToFront(sticker)
    sticker.classList.add("is-rotating")

    this.track(event.currentTarget, event.pointerId, {
      move: (e) => this.setTilt(sticker, before + angleAt(e) - origin),
      end: (_e, cancelled) => {
        sticker.classList.remove("is-rotating")
        this.swallowNextClick = true
        if (cancelled) return this.restore(sticker, { rotation: before })

        this.press(sticker)
        this.save(sticker, { rotation: before })
      }
    })
  }

  // Arrow keys on the handle move the sticker; with Shift they rotate it. Saved once the keys go quiet.
  adjustFromKeyboard(event) {
    const direction = { ArrowLeft: [-1, 0], ArrowUp: [0, -1], ArrowRight: [1, 0], ArrowDown: [0, 1] }[event.key]
    if (!direction) return
    event.preventDefault()

    const sticker = event.currentTarget.closest(".guestbook__sticker")
    if (!this.keyAdjust || this.keyAdjust.sticker !== sticker) {
      this.keyAdjust = {
        sticker,
        previous: {
          x: sticker.style.getPropertyValue("--x"),
          y: sticker.style.getPropertyValue("--y"),
          rotation: this.tiltOf(sticker)
        }
      }
    }
    this.bringToFront(sticker)

    if (event.shiftKey) {
      this.setTilt(sticker, this.tiltOf(sticker) + (direction[0] + direction[1]) * KEY_ROTATE_STEP)
    } else {
      const x = parseFloat(sticker.style.getPropertyValue("--x")) + direction[0] * KEY_MOVE_STEP
      const y = parseFloat(sticker.style.getPropertyValue("--y")) + direction[1] * KEY_MOVE_STEP
      sticker.style.setProperty("--x", this.clamp(x).toFixed(4))
      sticker.style.setProperty("--y", this.clamp(y).toFixed(4))
    }

    clearTimeout(this.keyAdjustSave)
    this.keyAdjustSave = setTimeout(() => {
      const { sticker, previous } = this.keyAdjust
      this.keyAdjust = null
      this.save(sticker, previous)
    }, 400)
  }

  // The art is a link to whoever placed it; a drag that ends on it must not follow the link.
  cancelClickAfterDrag(event) {
    if (!this.swallowNextClick) return
    this.swallowNextClick = false
    event.preventDefault()
  }

  // The sticker is drawn straight away; the server's reply replaces the whole guestbook, or drops it on failure.
  submit(source, spot, tilt) {
    if (source.disabled) return
    this.showPlaced(source, spot, tilt)
    source.disabled = true
    source.classList.add("is-used")

    this.kindTarget.value = source.dataset.kind
    this.xTarget.value = spot.x
    this.yTarget.value = spot.y
    this.rotationTarget.value = tilt
    this.formTarget.requestSubmit()
  }

  submitted(event) {
    if (!event.detail.success) Turbo.visit(window.location.href, { action: "replace" })
  }

  showPlaced(source, spot, tilt) {
    const sticker = document.createElement("li")
    sticker.className = "guestbook__sticker is-top"
    sticker.style.cssText = `--x: ${spot.x}; --y: ${spot.y}; --tilt: ${tilt}deg;`
    const art = document.createElement("span")
    art.className = `guestbook__art ${source.classList.contains("guestbook__art--avatar") ? "guestbook__art--avatar" : "guestbook__art--cut"}`
    art.append(source.querySelector("img").cloneNode(true))
    sticker.append(art)
    this.stickerTargets.forEach((other) => other.classList.remove("is-top"))
    this.pageTarget.querySelector(".guestbook__stickers").append(sticker)
    this.press(sticker)
  }

  randomSpot() {
    const pick = () => (this.marginValue + Math.random() * (1 - 2 * this.marginValue)).toFixed(4)
    return { x: pick(), y: pick() }
  }

  // One request in flight per sticker: a newer drag cancels the older save so replies can't apply out of order.
  async save(sticker, previous) {
    sticker.pendingSave?.abort()
    const controller = new AbortController()
    sticker.pendingSave = controller
    const body = new URLSearchParams({
      x: sticker.style.getPropertyValue("--x"),
      y: sticker.style.getPropertyValue("--y"),
      rotation: this.tiltOf(sticker)
    })
    try {
      const response = await fetch(sticker.dataset.url, {
        method: "PATCH",
        body,
        signal: controller.signal,
        headers: {
          "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content,
          "Accept": "application/json"
        }
      })
      // A redirect means the session is gone and nothing was saved.
      if (!response.ok || response.redirected) throw new Error(response.status)
    } catch (error) {
      if (error.name !== "AbortError") this.restore(sticker, previous)
    } finally {
      if (sticker.pendingSave === controller) sticker.pendingSave = null
    }
  }

  restore(sticker, previous) {
    if (previous.x !== undefined) sticker.style.setProperty("--x", previous.x)
    if (previous.y !== undefined) sticker.style.setProperty("--y", previous.y)
    if (previous.rotation !== undefined) this.setTilt(sticker, previous.rotation)
  }

  // Pointer capture keeps move/up events on the element after the pointer leaves it.
  // pointercancel and a lost capture (Turbo replacing the element mid-drag) end the gesture as cancelled.
  track(element, pointerId, { move, end }) {
    element.setPointerCapture(pointerId)
    const onMove = (e) => { if (e.pointerId === pointerId) move(e) }
    const finish = (e) => {
      if (e.pointerId !== pointerId) return
      element.removeEventListener("pointermove", onMove)
      element.removeEventListener("pointerup", finish)
      element.removeEventListener("pointercancel", finish)
      element.removeEventListener("lostpointercapture", finish)
      if (element.hasPointerCapture(pointerId)) element.releasePointerCapture(pointerId)
      end(e, e.type !== "pointerup")
    }
    element.addEventListener("pointermove", onMove)
    element.addEventListener("pointerup", finish)
    element.addEventListener("pointercancel", finish)
    element.addEventListener("lostpointercapture", finish)
  }

  showDragImage(source, tilt) {
    const image = source.querySelector("img").cloneNode(true)
    image.className = `guestbook__drag-image ${source.classList.contains("guestbook__art--avatar") ? "guestbook__art--avatar" : "guestbook__art--cut"}`
    image.style.setProperty("--tilt", `${tilt}deg`)
    document.body.append(image)
    this.dragImage = image
    source.classList.add("is-dragging")
  }

  hideDragImage(source) {
    source.classList.remove("is-dragging")
    this.pageTarget.classList.remove("is-receiving")
    this.dragImage?.remove()
    this.dragImage = null
  }

  moveDragImage(event, pageBox) {
    this.dragImage.style.left = `${event.clientX}px`
    this.dragImage.style.top = `${event.clientY}px`
    const over = Boolean(this.spotOn(event, pageBox))
    this.dragImage.classList.toggle("is-over", over)
    this.pageTarget.classList.toggle("is-receiving", over)
  }

  spotOn(event, box) {
    if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) return null

    return { x: this.clamp((event.clientX - box.left) / box.width).toFixed(4), y: this.clamp((event.clientY - box.top) / box.height).toFixed(4) }
  }

  // A class rather than a DOM move: re-inserting the element would drop its pointer capture mid-drag.
  bringToFront(sticker) {
    this.stickerTargets.forEach((other) => other.classList.remove("is-top"))
    sticker.classList.add("is-top")
  }

  press(sticker) {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return
    sticker.classList.add("is-pressing")
    sticker.addEventListener("animationend", () => sticker.classList.remove("is-pressing"), { once: true })
  }

  tiltOf(sticker) {
    return parseInt(sticker.style.getPropertyValue("--tilt"), 10) || 0
  }

  setTilt(sticker, degrees) {
    sticker.style.setProperty("--tilt", `${Math.round(this.wrap(degrees))}deg`)
  }

  randomTilt() {
    return Math.round(this.tiltMinValue + Math.random() * (this.tiltMaxValue - this.tiltMinValue))
  }

  clamp(value) {
    return Math.min(1 - this.marginValue, Math.max(this.marginValue, value))
  }

  wrap(degrees) {
    return ((((degrees + 180) % 360) + 360) % 360) - 180
  }
}
