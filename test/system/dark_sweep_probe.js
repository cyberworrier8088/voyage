(() => {
  const canvas = document.createElement("canvas")
  canvas.width = canvas.height = 1
  const ctx = canvas.getContext("2d", { willReadFrequently: true })
  const cache = new Map()

  const rgba = (css) => {
    if (cache.has(css)) return cache.get(css)
    ctx.clearRect(0, 0, 1, 1)
    ctx.fillStyle = "#000"
    ctx.fillStyle = css
    ctx.fillRect(0, 0, 1, 1)
    const [r, g, b, a] = ctx.getImageData(0, 0, 1, 1).data
    const value = { r, g, b, a: a / 255 }
    cache.set(css, value)
    return value
  }

  const over = (top, bottom) => ({
    r: top.r * top.a + bottom.r * (1 - top.a),
    g: top.g * top.a + bottom.g * (1 - top.a),
    b: top.b * top.a + bottom.b * (1 - top.a),
    a: 1
  })

  const lin = (c) => { c /= 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4 }
  const luminance = (c) => 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
  const oklabL = (c) => {
    const r = lin(c.r), g = lin(c.g), b = lin(c.b)
    const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
  }
  const ratio = (a, b) => {
    const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p)
    return (x + 0.05) / (y + 0.05)
  }
  const hex = (c) => "#" + [c.r, c.g, c.b].map((v) => Math.round(v).toString(16).padStart(2, "0")).join("")

  const ownFill = (el) => rgba(getComputedStyle(el).backgroundColor)

  // Composites every ancestor's fill from the root down; background images are ignored.
  const effectiveFill = (el) => {
    const chain = []
    for (let node = el; node && node.nodeType === 1; node = node.parentElement) chain.push(node)
    let color = rgba(getComputedStyle(document.documentElement).backgroundColor)
    if (color.a < 1) color = over(color, { r: 255, g: 255, b: 255, a: 1 })
    for (const node of chain.reverse()) {
      const fill = ownFill(node)
      if (fill.a > 0) color = over(fill, color)
    }
    return color
  }

  const key = (el) => {
    const parts = []
    for (let node = el; node && node !== document.body; node = node.parentElement) {
      let index = 1
      for (let sib = node.previousElementSibling; sib; sib = sib.previousElementSibling) if (sib.tagName === node.tagName) index++
      parts.unshift(`${node.tagName.toLowerCase()}:${index}`)
    }
    return parts.join(">")
  }

  const label = (el) => {
    const cls = typeof el.className === "string" ? el.className.trim().split(/\s+/).slice(0, 3).join(".") : ""
    return el.tagName.toLowerCase() + (cls ? "." + cls : "")
  }

  const visible = (el) => {
    const rect = el.getBoundingClientRect()
    if (rect.width < 2 || rect.height < 2) return false
    if (el.closest("[hidden], [aria-hidden='true'], dialog:not([open]), details:not([open]) > :not(summary)")) return false
    const style = getComputedStyle(el)
    if (style.visibility !== "visible") return false
    for (let node = el; node && node.nodeType === 1; node = node.parentElement) {
      const s = getComputedStyle(node)
      if (s.display === "none" || Number(s.opacity) < 0.2) return false
      if (s.clip === "rect(0px, 0px, 0px, 0px)" || s.clipPath === "inset(50%)") return false
    }
    return true
  }

  const surfaces = []
  const text = []

  for (const el of document.body.querySelectorAll("*")) {
    if (["SCRIPT", "STYLE", "SVG", "PATH", "IMG", "VIDEO", "CANVAS", "TEMPLATE", "OPTION"].includes(el.tagName.toUpperCase())) continue
    if (!visible(el)) continue

    const fill = ownFill(el)
    const rect = el.getBoundingClientRect()
    const overImage = () => document.elementsFromPoint(rect.x + rect.width / 2, rect.y + rect.height / 2)
      .some((hit) => ["IMG", "VIDEO", "CANVAS"].includes(hit.tagName) && !el.contains(hit))
    if (fill.a > 0.05 && rect.width >= 24 && rect.height >= 12 && el.parentElement && !overImage()) {
      const behind = effectiveFill(el.parentElement)
      const mine = over(fill, behind)
      const step = oklabL(mine) - oklabL(behind)
      if (Math.abs(step) > 0.005) {
        surfaces.push({
          key: key(el), el: label(el), step: Math.round(step * 1000) / 1000,
          fill: hex(mine), behind: hex(behind),
          text: el.innerText?.trim().slice(0, 50) ?? "",
          at: [Math.round(rect.x), Math.round(rect.y + window.scrollY), Math.round(rect.width), Math.round(rect.height)]
        })
      }
    }

    const ownText = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim().length > 0)
    if (!ownText) continue
    const style = getComputedStyle(el)
    const bg = effectiveFill(el)
    const fg = over(rgba(style.color), bg)
    const size = parseFloat(style.fontSize)
    const bold = Number(style.fontWeight) >= 700
    const large = size >= 24 || (bold && size >= 18.66)
    const disabled = el.closest(":disabled, [aria-disabled='true']")
    text.push({
      key: key(el), el: label(el), ratio: Math.round(ratio(fg, bg) * 100) / 100,
      min: disabled ? 0 : large ? 3 : 4.5, color: hex(fg), bg: hex(bg),
      text: [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent.trim()).join(" ").slice(0, 50),
      at: [Math.round(rect.x), Math.round(rect.y + window.scrollY)]
    })
  }

  return { surfaces, text }
})()
