import { Controller } from "@hotwired/stimulus"

// Controller, not an inline `onchange`, since CSP has no unsafe-inline for
// scripts. The <noscript> submit button covers the no-JS case.
export default class extends Controller {
  submit(event) {
    ;(event.currentTarget.form || this.element).requestSubmit()
  }
}
