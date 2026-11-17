import { Controller } from "@hotwired/stimulus"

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
    for (const input of this.element.querySelectorAll(".avatar-maker__parts input:checked")) {
      input.dispatchEvent(new Event("change", { bubbles: true }))
    }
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
    // The wrapper carries the outline filter; some browsers keep painting a filtered element after its child is hidden.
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

  // A paired layer (the other eye) follows the same pick.
  set(event) {
    const { layer, value, also } = event.currentTarget.dataset
    this.choose(this.element.querySelector(`input[name="avatar[${layer}]"][value="${value}"]`))
    if (also) this.choose(this.element.querySelector(`input[name="avatar[${also}]"][value="${value}"]`))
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

  // Swatches are not submitted: each group has one hidden field, and the same group can be offered on more
  // than one tab, so every swatch set for it follows the pick.
  paint(event) {
    const { group } = event.target.dataset
    const { value } = event.target
    for (const element of [...this.layerTargets, ...this.thumbTargets]) {
      if (element.dataset.group === group) element.style.backgroundColor = `#${value}`
    }
    for (const field of this.colorTargets) {
      if (field.dataset.group === group) field.value = value
    }
    for (const input of this.element.querySelectorAll(`input[type=radio][data-group="${group}"]`)) {
      input.checked = input.value === value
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
    for (const box of this.element.querySelectorAll(".avatar-maker__parts input[type=checkbox][data-layer]")) {
      box.checked = Math.random() < 0.5
      box.dispatchEvent(new Event("change", { bubbles: true }))
    }
  }

  choose(input) {
    if (!input || input.disabled) return

    input.checked = true
    input.dispatchEvent(new Event("change", { bubbles: true }))
  }
}
