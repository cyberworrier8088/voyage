import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["card", "frame", "tagline", "bio"]

  update({ target }) {
    switch (target.name) {
      case "user[tagline]": return this.#text(this.taglineTarget, target.value)
      case "user[bio]": return this.#text(this.bioTarget, target.value)
      case "user[card_color]": return this.#modifier(this.cardTarget, "profile-card--", target.value)
      case "user[profile_frame]": return this.#modifier(this.frameTarget, "profile-card__frame--", target.value)
    }
  }

  #text(element, value) {
    element.textContent = value
    element.hidden = value.trim() === ""
  }

  #modifier(element, prefix, value) {
    element.classList.remove(...[...element.classList].filter((name) => name.startsWith(prefix)))
    if (value) element.classList.add(prefix + value)
  }
}
