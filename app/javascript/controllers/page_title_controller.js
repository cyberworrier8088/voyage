import { Controller } from "@hotwired/stimulus"

// A Turbo Frame swap keeps the document title of the page that was first loaded.
export default class extends Controller {
  static values = { text: String }

  connect() {
    document.title = this.textValue
  }
}
