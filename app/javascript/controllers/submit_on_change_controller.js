import { Controller } from "@hotwired/stimulus"

// Controller, not inline onchange, since CSP has no unsafe-inline for scripts.
export default class extends Controller {
  submit(event) {
    ;(event.currentTarget.form || this.element).requestSubmit()
  }
}
