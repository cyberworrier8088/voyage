import { Controller } from "@hotwired/stimulus"

// Submits the form as soon as a control in it changes, for the filters that
// are a single dropdown and nothing else: the shop's region, where every price
// and every availability on the page answers to it.
//
// This is a controller rather than an `onchange` attribute because the CSP
// carries no `unsafe-inline` for scripts, so an inline handler is refused by
// the browser and the dropdown silently does nothing. The submit button inside
// `<noscript>` is what answers when there is no JavaScript at all.
export default class extends Controller {
  submit(event) {
    ;(event.currentTarget.form || this.element).requestSubmit()
  }
}
