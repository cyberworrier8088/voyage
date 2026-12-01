import { Controller } from "@hotwired/stimulus"

// Saturation and lightness are percentages, hue is degrees; the result is six lowercase hex digits.
const hslToHex = (hue, saturation, lightness) => {
  const s = saturation / 100
  const l = lightness / 100
  const a = s * Math.min(l, 1 - l)
  const channel = (n) => {
    const k = (n + hue / 30) % 12
    const value = l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1))
    return Math.round(value * 255).toString(16).padStart(2, "0")
  }
  return channel(0) + channel(8) + channel(4)
}

// Each slider has 25 snapped positions. Hue spreads over the colour wheel; saturation and lightness run from 0 to 100.
const sliderValue = (name, position) => (name === "hue" ? (position * 360) / 25 : (position * 100) / 24)
const sliderPosition = (name, value) => (name === "hue" ? Math.round((value * 25) / 360) % 25 : Math.round((value * 24) / 100))

const shadeHex = (hex) => hex.match(/../g).map((pair) => Math.round(parseInt(pair, 16) * 0.55).toString(16).padStart(2, "0")).join("")

const hexToHsl = (hex) => {
  const [r, g, b] = hex.match(/../g).map((pair) => parseInt(pair, 16) / 255)
  const max = Math.max(r, g, b)
  const min = Math.min(r, g, b)
  const delta = max - min
  const lightness = (max + min) / 2
  const saturation = delta === 0 ? 0 : delta / (1 - Math.abs(2 * lightness - 1))
  let hue = 0
  if (delta !== 0 && max === r) hue = ((g - b) / delta) % 6
  else if (delta !== 0 && max === g) hue = (b - r) / delta + 2
  else if (delta !== 0) hue = (r - g) / delta + 4
  return {
    hue: Math.round((hue * 60 + 360) % 360) % 360,
    saturation: Math.round(saturation * 100),
    lightness: Math.round(lightness * 100),
  }
}

export default class extends Controller {
  static targets = ["layer", "fixed", "part", "thumb", "tab", "panel", "color", "hand", "note", "flip", "quick",
                    "slot", "tray", "current", "currentFixed"]

  // Browsers restore form picks on reload and history navigation after the page is drawn, so the preview is
  // rebuilt from whatever is checked, again once the page has fully shown.
  connect() {
    this.sync()
    this.boundSync = () => this.sync()
    window.addEventListener("pageshow", this.boundSync)
  }

  disconnect() {
    window.removeEventListener("pageshow", this.boundSync)
  }

  sync() {
    for (const input of this.element.querySelectorAll(".avatar-maker__parts :is(input:checked, input[type=checkbox])")) {
      input.dispatchEvent(new Event("change", { bubbles: true }))
    }
    for (const field of this.colorTargets) this.paintGroup(field.dataset.group, field.value)
  }

  // Sends only the avatar fields, so a typed email never ends up in the download URL.
  download(event) {
    const link = event.currentTarget
    const url = new URL(link.href)
    url.search = ""
    for (const [key, value] of new FormData(this.element)) {
      if (key.startsWith("avatar[")) url.searchParams.append(key, value)
    }
    link.href = url
  }

  show(event) {
    const { tab } = event.currentTarget.dataset
    for (const button of this.tabTargets) button.setAttribute("aria-selected", button.dataset.tab === tab)
    for (const panel of this.panelTargets) panel.hidden = panel.dataset.tab !== tab
  }

  // A resync replays radios in page order, so a hand's change can arrive after its arm's change already cleared it.
  pick(event) {
    if (!event.target.checked) return

    const { layer, src, fixed, hand, thumb, fixedThumb } = event.target.dataset
    // More than one preview can follow the same picks, such as a small portrait next to the full one.
    for (const element of this.layerTargets.filter((target) => target.dataset.layer === layer)) {
      element.style.maskImage = src ? `url(${src})` : ""
      element.hidden = !src
    }
    for (const part of this.partTargets.filter((target) => target.dataset.layer === layer)) part.hidden = !src
    for (const overlay of this.fixedTargets.filter((target) => target.dataset.layer === layer)) {
      overlay.style.backgroundImage = fixed ? `url(${fixed})` : ""
      overlay.hidden = !fixed
    }
    if (hand) this.allowHand(hand, event.target.dataset.raised === "true")
    const flip = this.flipTargets.find((target) => target.dataset.layer === layer)
    if (flip) flip.hidden = !src || event.target.dataset.symmetric === "true"
    for (const button of this.quickTargets.filter((target) => target.dataset.layer === layer)) {
      button.setAttribute("aria-pressed", button.dataset.value === event.target.value)
    }
    for (const current of this.currentTargets.filter((target) => target.dataset.layer === layer)) {
      current.style.maskImage = src ? `url(${thumb})` : ""
      current.hidden = !src
    }
    for (const overlay of this.currentFixedTargets.filter((target) => target.dataset.layer === layer)) {
      overlay.style.backgroundImage = fixedThumb ? `url(${fixedThumb})` : ""
      overlay.hidden = !fixedThumb
    }
  }

  // A paired layer (the other eye) follows the same pick. A list layer keeps only the item picked.
  set(event) {
    const { layer, value, also } = event.currentTarget.dataset
    this.clearItems(layer, value)
    this.choose(this.inputFor(layer, value))
    if (also) this.choose(this.inputFor(also, value))
  }

  inputFor(layer, value) {
    return this.element.querySelector(`input[name^="avatar[${layer}]"][value="${value}"]`)
  }

  clearItems(layer, keep) {
    for (const box of this.element.querySelectorAll(`input[type=checkbox][data-item][data-layer="${layer}"]`)) {
      if (box.value === keep || !box.checked) continue

      box.checked = false
      box.dispatchEvent(new Event("change", { bubbles: true }))
    }
  }

  // Each item of a list layer shows or hides its own art. The landing slot shows the first item chosen.
  toggle(event) {
    const { layer, item } = event.target.dataset
    const { checked } = event.target
    for (const element of [ ...this.layerTargets, ...this.fixedTargets ]) {
      if (element.dataset.layer === layer && element.dataset.item === item) element.hidden = !checked
    }
    const boxes = [ ...this.element.querySelectorAll(`input[type=checkbox][data-item][data-layer="${layer}"]`) ]
    const first = boxes.find((box) => box.checked)
    const flip = this.flipTargets.find((target) => target.dataset.layer === layer)
    if (flip) flip.hidden = !boxes.some((box) => box.checked && box.dataset.symmetric !== "true")
    for (const button of this.quickTargets.filter((target) => target.dataset.layer === layer)) {
      const value = button.dataset.value
      button.setAttribute("aria-pressed", value === "none" ? !first : Boolean(this.inputFor(layer, value)?.checked))
    }
    for (const current of this.currentTargets.filter((target) => target.dataset.layer === layer)) {
      current.style.maskImage = first ? `url(${first.dataset.thumb})` : ""
      current.hidden = !first
    }
    for (const overlay of this.currentFixedTargets.filter((target) => target.dataset.layer === layer)) {
      overlay.style.backgroundImage = first?.dataset.fixedThumb ? `url(${first.dataset.fixedThumb})` : ""
      overlay.hidden = !first?.dataset.fixedThumb
    }
  }

  tray(event) {
    const { tab } = event.currentTarget.dataset
    const open = event.currentTarget.getAttribute("aria-expanded") !== "true"
    for (const button of this.slotTargets) button.setAttribute("aria-expanded", open && button.dataset.tab === tab)
    for (const tray of this.trayTargets) tray.hidden = !(open && tray.dataset.tab === tab)
  }

  flip(event) {
    const { layer } = event.target.dataset
    const { checked } = event.target
    for (const part of this.partTargets.filter((target) => target.dataset.layer === layer)) {
      part.classList.toggle("avatar-maker__part--flipped", checked)
    }
    this.element.querySelector(`.avatar-maker__options[data-layer="${layer}"]`).classList.toggle("avatar-maker__options--flipped", checked)
  }

  // Hands are only offered with the raised arm on that side; otherwise the tiles grey out and the hand is cleared.
  allowHand(hand, raised) {
    const options = this.handTargets.find((target) => target.dataset.layer === hand)
    const note = this.noteTargets.find((target) => target.dataset.layer === hand)
    options.classList.toggle("avatar-maker__options--off", !raised)
    note.hidden = raised
    for (const input of options.querySelectorAll("input[type=radio]")) {
      if (input.value !== "none") input.disabled = !raised
    }
    if (!raised) this.choose(options.querySelector("input[value=none]"))
  }

  raise(event) {
    this.choose(this.element.querySelector(`input[name="avatar[${event.currentTarget.dataset.layer}]"][data-raised=true]`))
  }

  // Sliders are not submitted: each group has one hidden field, and the same group can be offered on more than
  // one tab, so every slider set for it follows the change. The slider being dragged keeps its own values.
  tint(event) {
    const wrapper = event.target.closest(".avatar-maker__color")
    const channel = (name) => sliderValue(name, Number(wrapper.querySelector(`input[data-channel="${name}"]`).value))
    this.paintGroup(wrapper.dataset.group, hslToHex(channel("hue"), channel("saturation"), channel("lightness")), wrapper)
  }

  setSliders(wrapper, hsl) {
    for (const [name, value] of Object.entries(hsl)) {
      wrapper.querySelector(`input[data-channel="${name}"]`).value = sliderPosition(name, value)
    }
  }

  // The saturation and lightness tracks show the colour as it is now, so each group carries its current hue.
  tracks(wrapper) {
    for (const name of [ "hue", "saturation", "lightness" ]) {
      const value = sliderValue(name, Number(wrapper.querySelector(`input[data-channel="${name}"]`).value))
      wrapper.style.setProperty(`--${name}`, name === "hue" ? value : `${value}%`)
    }
  }

  paintGroup(group, hex, source = null) {
    if (group === "neckwear") this.paintGroup("neckwear_shade", shadeHex(hex))
    for (const element of [...this.layerTargets, ...this.thumbTargets]) {
      if (element.dataset.group === group) element.style.backgroundColor = `#${hex}`
    }
    for (const field of this.colorTargets) {
      if (field.dataset.group === group) field.value = hex
    }
    for (const wrapper of this.element.querySelectorAll(`.avatar-maker__color[data-group="${group}"]`)) {
      wrapper.querySelector(".avatar-maker__color-preview").style.backgroundColor = `#${hex}`
      if (wrapper !== source) this.setSliders(wrapper, hexToHsl(hex))
      this.tracks(wrapper)
    }
  }

  mirror(event) {
    const { from, to } = event.currentTarget.dataset
    const chosen = this.element.querySelector(`input[name="avatar[${from}]"]:checked`)
    if (!chosen) return

    this.choose(this.element.querySelector(`input[name="avatar[${to}]"][value="${chosen.value}"]`))
  }

  // Arms sit before hands in the form, so each hand is drawn after its arm pick has enabled or disabled the tiles.
  shuffle() {
    const names = new Set([...this.element.querySelectorAll(".avatar-maker__parts input[type=radio]")].map((input) => input.name))
    for (const name of names) {
      const inputs = [...this.element.querySelectorAll(`.avatar-maker__parts input[type=radio][name="${name}"]:enabled`)]
      const unique = [...new Map(inputs.map((input) => [input.value, input])).values()]
      if (unique.length) this.choose(unique[Math.floor(Math.random() * unique.length)])
    }
    for (const box of this.element.querySelectorAll(".avatar-maker__parts input[type=checkbox][data-layer]:not([data-item])")) {
      box.checked = Math.random() < 0.5
      box.dispatchEvent(new Event("change", { bubbles: true }))
    }
    const items = [ ...this.element.querySelectorAll(".avatar-maker__parts input[type=checkbox][data-item]") ]
    for (const layer of new Set(items.map((box) => box.dataset.layer))) {
      const boxes = items.filter((box) => box.dataset.layer === layer && !box.disabled)
      const picked = boxes.sort(() => Math.random() - 0.5).slice(0, Math.floor(Math.random() * 3))
      for (const box of boxes) {
        box.checked = picked.includes(box)
        box.dispatchEvent(new Event("change", { bubbles: true }))
      }
    }
    this.shuffleColors()
  }

  // Mirrors Avatar.random: the background never matches the body, and an ink never matches the colour it outlines.
  shuffleColors() {
    const sample = (list) => list[Math.floor(Math.random() * list.length)]
    const fields = this.colorTargets.filter((field) => field.dataset.palette)
    const valueOf = (group) => fields.find((field) => field.dataset.group === group)?.value
    const avoidOf = (field) => field.dataset.fill || (field.dataset.group === "background" ? "body" : null)
    const order = (field) => (field.dataset.fill ? 2 : field.dataset.group === "background" ? 1 : 0)
    for (const field of fields.sort((a, b) => order(a) - order(b))) {
      const avoid = avoidOf(field) && valueOf(avoidOf(field))
      this.paintGroup(field.dataset.group, sample(field.dataset.palette.split(" ").filter((hex) => hex !== avoid)))
    }
  }

  choose(input) {
    if (!input || input.disabled) return

    input.checked = true
    input.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
