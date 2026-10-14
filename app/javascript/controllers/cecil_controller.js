import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  chest(event) {
    this.dispatch("chest", { detail: { ...event.currentTarget.dataset, opener: event.currentTarget } })
  }
}
