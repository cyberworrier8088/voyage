import { SETTINGS, SETTINGS_CHANGED, chosen, reducedMotion } from "settings"

const GIF_URL = /^data:image\/gif|\.gif(?:[?#]|$)/i
const STILL = "canvas[data-still-frame]"
const PLAYABLE = `${STILL}[role="button"]`
// A still inside a link, button or click handler leaves the click to that control.
const INSIDE_CONTROL = "a, button, [role='button'], label, summary, [data-action*='click']"
// Emotes, avatars and stickers are shown smaller than this and get no play mark.
const PLAYABLE_SIDE = 120
const drawnSources = new WeakMap()
const observer = new MutationObserver(syncChanged)
let observing = false

// Bundled WebP files that animate, listed by AnimatedImages. An uploaded animated WebP is not known and keeps playing.
let bundledPaths = null

function bundledAnimation(img) {
  if (!/\.webp(?:[?#]|$)/i.test(img.src)) return false

  const listed = document.querySelector("meta[name='animated-images']")?.content
  if (listed) bundledPaths ??= new Set(JSON.parse(listed))
  return bundledPaths?.has(new URL(img.src, location.href).pathname) ?? false
}

function animates(img) {
  return GIF_URL.test(img.src) || bundledAnimation(img)
}

// After a src change, currentSrc and the decoded image stay on the old file until the new one loads.
function showsGif(img) {
  return animates(img) && img.currentSrc === img.src && img.complete && img.naturalWidth > 0
}

// The canvas does not copy `hidden`, so an img hidden that way stays, or goes back to being, a plain img.
function frozenCorrectly(canvas) {
  const img = canvas.querySelector("img")
  return img !== null && !img.hidden && drawnSources.get(canvas) === img.src
}

// An img that is not laid out, such as one in a closed panel, is measured by its file size.
function playable(img) {
  const box = img.getBoundingClientRect()
  const side = Math.min(box.width || img.naturalWidth, box.height || img.naturalHeight)
  return side >= PLAYABLE_SIDE && !img.closest(INSIDE_CONTROL) && !bundledAnimation(img)
}

function freeze(img) {
  const canPlay = playable(img)
  const canvas = document.createElement("canvas")
  canvas.width = img.naturalWidth
  canvas.height = img.naturalHeight
  canvas.getContext("2d").drawImage(img, 0, 0)
  canvas.className = img.className
  canvas.style.cssText = img.style.cssText
  canvas.dataset.stillFrame = ""
  if (canPlay) {
    drawPlayMark(canvas)
    canvas.tabIndex = 0
    canvas.setAttribute("role", "button")
    canvas.setAttribute("aria-label", img.alt ? `Play GIF: ${img.alt}` : "Play GIF")
  } else if (img.alt) {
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

// Drawn into the bitmap: a canvas has no pseudo-elements, and a wrapper would change the sibling order CSS relies on.
function drawPlayMark(canvas) {
  const context = canvas.getContext("2d")
  const colors = getComputedStyle(document.documentElement)
  const x = canvas.width / 2
  const y = canvas.height / 2
  const radius = Math.max(10, Math.min(canvas.width, canvas.height) * 0.13)

  context.globalAlpha = 0.8
  context.fillStyle = colors.getPropertyValue("--color-ink-900") || "#000"
  context.beginPath()
  context.arc(x, y, radius, 0, Math.PI * 2)
  context.fill()

  context.globalAlpha = 1
  context.fillStyle = colors.getPropertyValue("--color-paper-50") || "#fff"
  context.beginPath()
  context.moveTo(x - radius * 0.3, y - radius * 0.45)
  context.lineTo(x + radius * 0.5, y)
  context.lineTo(x - radius * 0.3, y + radius * 0.45)
  context.closePath()
  context.fill()
}

function play(canvas) {
  const img = canvas.querySelector("img")
  if (!img) return

  const focused = document.activeElement === canvas
  img.dataset.stillFramePlaying = ""
  unfreeze(canvas)
  if (focused) {
    img.tabIndex = -1
    img.focus({ preventScroll: true })
  }
}

// Whatever the page has put inside the canvas since takes its place, so nothing stays hidden in it.
function unfreeze(canvas) {
  canvas.replaceWith(...canvas.childNodes)
}

function freezable(img) {
  const playing = "stillFramePlaying" in img.dataset
  return showsGif(img) && !img.hidden && !playing && !img.parentElement?.matches(STILL)
}

// A GIF plays while its file is still arriving, and its still can only be drawn once the whole file is here.
// CSS hides the img until then. A file that fails to load counts as complete.
function hideWhileLoading(img) {
  const playing = "stillFramePlaying" in img.dataset
  img.toggleAttribute("data-still-frame-pending", animates(img) && !img.complete && !playing)
}

// A canvas missing from drawnSources is a clone from Turbo's page cache, which has no bitmap.
function update(img) {
  hideWhileLoading(img)
  const canvas = img.parentElement?.matches(STILL) ? img.parentElement : null
  if (canvas && !frozenCorrectly(canvas)) unfreeze(canvas)
  if (freezable(img)) freeze(img)
}

// Only runs while the mode is on, and only looks at the nodes that changed: the map changes the page many times a second.
function syncChanged(records) {
  const imgs = new Set()
  const canvases = new Set()

  records.forEach((record) => {
    if (record.type === "attributes") {
      if (record.target instanceof HTMLImageElement) imgs.add(record.target)
      return
    }
    // The page removed or replaced the img that sits inside a still.
    if (record.target instanceof Element && record.target.matches(STILL)) canvases.add(record.target)
    record.addedNodes.forEach((node) => {
      if (!(node instanceof Element)) return
      if (node instanceof HTMLImageElement) imgs.add(node)
      if (node.matches(STILL)) canvases.add(node)
      node.querySelectorAll("img").forEach((img) => imgs.add(img))
      node.querySelectorAll(STILL).forEach((canvas) => canvases.add(canvas))
    })
  })

  canvases.forEach((canvas) => { if (canvas.isConnected && !frozenCorrectly(canvas)) unfreeze(canvas) })
  imgs.forEach((img) => { if (img.isConnected) update(img) })
}

function sync() {
  const on = chosen(SETTINGS.reduced) || reducedMotion()
  document.querySelectorAll(STILL).forEach((canvas) => {
    if (!on || !frozenCorrectly(canvas)) unfreeze(canvas)
  })

  if (on) {
    Array.from(document.images).forEach(update)
  } else {
    document.querySelectorAll("img[data-still-frame-pending]").forEach((img) => img.removeAttribute("data-still-frame-pending"))
  }

  if (on === observing) return
  observing = on
  if (on) {
    observer.observe(document.documentElement, { childList: true, subtree: true, attributeFilter: [ "src", "hidden" ] })
  } else {
    observer.disconnect()
  }
}

// load and error do not bubble, so they are only seen in the capture phase.
const loaded = ({ target }) => {
  if (observing && target instanceof HTMLImageElement) update(target)
}
document.addEventListener("load", loaded, true)
document.addEventListener("error", loaded, true)
document.addEventListener("click", ({ target }) => {
  if (target instanceof Element && target.matches(PLAYABLE)) play(target)
})
document.addEventListener("keydown", (event) => {
  if (event.key !== "Enter" && event.key !== " ") return
  if (!(event.target instanceof Element) || !event.target.matches(PLAYABLE)) return

  event.preventDefault()
  play(event.target)
})
window.addEventListener(SETTINGS_CHANGED, sync)
window.matchMedia?.("(prefers-reduced-motion: reduce)").addEventListener("change", sync)
sync()
