import { SETTINGS, SETTINGS_CHANGED, chosen, reducedMotion } from "settings"

const GIF_URL = /^data:image\/gif|\.gif(?:[?#]|$)/i
const STILL = "canvas[data-still-frame]"
const drawnSources = new WeakMap()
const observer = new MutationObserver(sync)
let observing = false

// After a src change, currentSrc and the decoded image stay on the old file until the new one loads.
function showsGif(img) {
  return GIF_URL.test(img.src) && img.currentSrc === img.src && img.complete && img.naturalWidth > 0
}

// The canvas does not copy `hidden`, so an img hidden that way stays, or goes back to being, a plain img.
function frozenCorrectly(canvas) {
  const img = canvas.querySelector("img")
  return img !== null && !img.hidden && drawnSources.get(canvas) === img.src
}

function freeze(img) {
  const canvas = document.createElement("canvas")
  canvas.width = img.naturalWidth
  canvas.height = img.naturalHeight
  canvas.getContext("2d").drawImage(img, 0, 0)
  canvas.className = img.className
  canvas.style.cssText = img.style.cssText
  canvas.dataset.stillFrame = ""
  if (img.alt) {
    canvas.setAttribute("role", "img")
    canvas.setAttribute("aria-label", img.alt)
  } else {
    canvas.setAttribute("aria-hidden", "true")
  }
  drawnSources.set(canvas, img.src)
  img.replaceWith(canvas)
  // Inside the canvas the img is not rendered, but it keeps its listeners, and its siblings keep their positions.
  canvas.append(img)
}

function unfreeze(canvas) {
  const img = canvas.querySelector("img")
  if (img) {
    canvas.replaceWith(img)
  } else {
    canvas.remove()
  }
}

function sync() {
  const on = chosen(SETTINGS.reduced) || reducedMotion()
  // A canvas missing from drawnSources is a clone from Turbo's page cache, which has no bitmap.
  document.querySelectorAll(STILL).forEach((canvas) => {
    if (!on || !frozenCorrectly(canvas)) unfreeze(canvas)
  })

  if (on) {
    Array.from(document.images).forEach((img) => {
      if (showsGif(img) && !img.hidden && !img.parentElement?.matches(STILL)) freeze(img)
    })
  }

  if (on === observing) return
  observing = on
  if (on) {
    observer.observe(document.documentElement, { childList: true, subtree: true, attributeFilter: [ "src", "hidden" ] })
  } else {
    observer.disconnect()
  }
}

// load does not bubble, so it is only seen in the capture phase.
document.addEventListener("load", ({ target }) => {
  if (observing && target instanceof HTMLImageElement) sync()
}, true)
window.addEventListener(SETTINGS_CHANGED, sync)
window.matchMedia?.("(prefers-reduced-motion: reduce)").addEventListener("change", sync)
sync()
