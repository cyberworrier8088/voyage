import { Controller } from "@hotwired/stimulus"
import { THEME_CHANGED } from "settings"

const YEAR = 60 * 60 * 24 * 365

export default class extends Controller {
  choose({ target }) {
    const choice = target.value
    document.cookie = `theme=${choice}; path=/; max-age=${YEAR}; samesite=lax`

    if (document.body.dataset.themeForced) {
      // Saved in the cookie for other pages only.
    } else if (choice === "system") {
      document.documentElement.removeAttribute("data-theme")
    } else {
      document.documentElement.dataset.theme = choice
    }

    // The settings page and the settings panel each have a picker; keep both on the same choice.
    document.querySelectorAll(`.theme-picker__input[value="${choice}"]`).forEach((input) => { input.checked = true })
    window.dispatchEvent(new CustomEvent(THEME_CHANGED))
  }
}
