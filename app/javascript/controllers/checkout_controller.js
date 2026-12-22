import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "error", "step", "steps", "mark", "shippingStep", "addressChoice", "manualAddress", "addressInput"]
  static values = { addressesUrl: String }

  connect() {
    this.step = 0
    this.addressChanged()
    this.showStep()
  }

  addressChanged() {
    if (!this.hasManualAddressTarget) return

    const manual = !this.hasAddressChoiceTarget || !this.addressChoiceTarget.value
    this.manualAddressTarget.hidden = !manual
    this.addressInputTarget.disabled = !manual
    this.addressInputTarget.required = manual
  }

  // Catches Enter in the quantity field, which would otherwise submit past the dialog.
  guard(event) {
    if (this.loadingAddresses) {
      event.preventDefault()
      return
    }
    if (!this.dialogTarget.open) {
      event.preventDefault()
      this.open()
    }
  }

  async open() {
    if (this.dialogTarget.open) return
    const fields = this.element.querySelectorAll("#quantity, [name^='option_value_ids[']")
    for (const field of fields) if (!field.reportValidity()) return

    this.dialogTarget.showModal()
    this.step = 0
    this.showStep()
    if (!this.hasAddressesUrlValue || this.loadingAddresses) return

    this.loadingAddresses = true
    const status = document.createElement("p")
    status.className = "mt-2 text-sm text-ink-700"
    status.setAttribute("role", "status")
    status.textContent = "Loading saved addresses…"
    this.shippingStepTarget.append(status)
    try {
      const response = await fetch(this.addressesUrlValue, { signal: AbortSignal.timeout(12000) })
      if (!response.ok || response.redirected) throw new Error("Addresses unavailable")
      this.shippingStepTarget.innerHTML = await response.text()
      this.addressChanged()
      if (this.dialogTarget.open && this.step === 0 && this.hasAddressChoiceTarget) this.addressChoiceTarget.focus()
    } catch {
      status.textContent = "Saved addresses could not be loaded. You can continue with the address shown."
    } finally {
      this.loadingAddresses = false
    }
  }

  closed() {
    this.errorTarget.replaceChildren()
  }

  // Validated per-step since a browser skips validating hidden fields; the final submit alone wouldn't catch it.
  next() {
    if (this.loadingAddresses) return
    const field = this.stepTargets[this.step].querySelector("input:not(:disabled), textarea:not(:disabled), select")
    if (field && !field.reportValidity()) return

    this.step = Math.min(this.step + 1, this.stepTargets.length - 1)
    this.showStep()
  }

  back() {
    this.step = Math.max(this.step - 1, 0)
    this.showStep()
  }

  showStep() {
    this.stepTargets.forEach((step, i) => { step.hidden = i !== this.step })
    this.markTargets.forEach((mark, i) => mark.classList.toggle("is-on", i <= this.step))
    if (this.hasStepsTarget) {
      this.stepsTarget.setAttribute("aria-label", `Step ${this.step + 1} of ${this.stepTargets.length}`)
    }
    // Hiding the step that held the pressed button drops focus to body.
    this.stepTargets[this.step].querySelector("input, textarea, select, button, a[href]")?.focus()
  }
}
