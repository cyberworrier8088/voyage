import { Controller } from "@hotwired/stimulus"

// The rail on the overview, and the dialog its keys open onto.
//
// The dialog is an enhancement and is treated as one: the keys are ordinary
// links to ordinary addresses in the markup, and it is this controller that
// aims them at the frame on connect. So the failure mode of everything here
// not running is a plain navigation to the same page the dialog would have
// shown — which is the page it *is* showing, since the frame loads the real
// route rather than a copy of it.
//
// Everything a modal owes — the focus trap, the inert background, Esc — comes
// from `showModal()` rather than from anything written here. The only reason
// this file is longer than two methods is putting the frame back afterwards.
export default class extends Controller {
  static targets = ["dialog", "key"]

  connect() {
    // What the frame looks like with nothing in it, kept so the next key does
    // not open onto the last key's panel while its own is still in flight.
    this.blank = this.frame.innerHTML
    this.keyTargets.forEach((key) => { key.dataset.turboFrame = FRAME })

    // Turbo caches the page as it stood when you left it. Leave through the
    // fullscreen link with the dialog open and that is what the back button
    // restores: a modal over the map that nothing on screen ever opened.
    document.addEventListener("turbo:before-cache", this.shut)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.shut)
    // Back to plain links, so a rail whose controller has gone still goes
    // somewhere rather than loading pages into a dialog nothing can open.
    this.keyTargets.forEach((key) => { delete key.dataset.turboFrame })
  }

  // Not prevented: the click is Turbo's as well, and it is Turbo's half that
  // fetches the route into the frame. This half only opens the box it lands in.
  open(event) {
    this.invoker = event.currentTarget
    // The dialog is named after whichever key opened it, so a screen reader
    // announces "Inventory" rather than a generic panel that could be any of
    // the three. Off a Stimulus param rather than the key's own text, which
    // has a decorative glyph in it.
    this.dialogTarget.setAttribute("aria-label", event.params.title)

    if (!this.dialogTarget.open) this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  // A click that lands on the dialog element itself landed on its backdrop:
  // everything inside it is a child, so anything else has a nearer target.
  clickedOutside(event) {
    if (event.target === this.dialogTarget) this.dialogTarget.close()
  }

  // Fires however it was closed — the ✕, the backdrop, or Esc, which is the
  // one this could not have implemented for itself.
  closed() {
    // `src` as well as the markup: with the attribute left on, pressing the
    // same key again sets the frame's src to what it already is, and a frame
    // does not reload for that.
    this.frame.removeAttribute("src")
    this.frame.innerHTML = this.blank

    // Focus goes back where it came from, or it lands on <body> and a keyboard
    // has to walk the whole rail again to get back to where it was.
    if (!this.leaving && this.invoker?.isConnected) this.invoker.focus()
  }

  shut = () => {
    this.leaving = true
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  get frame() {
    return this.element.querySelector(`turbo-frame#${FRAME}`)
  }
}

// Shared with Ui::HudComponent::FRAME and the dialog in the overview template.
const FRAME = "hud"
