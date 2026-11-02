import "@hotwired/turbo-rails"
import "controllers"

// A form rendered with a 422 only fires turbo:render; a full page load only fires turbo:load.
// Turbo scrolls to the top after turbo:render, so the scroll waits a frame.
function focusInvalidField() {
  const field = document.querySelector("[aria-invalid='true']")
  if (!field) return

  field.focus({ preventScroll: true })
  requestAnimationFrame(() => field.scrollIntoView({ block: "center" }))
}

document.addEventListener("turbo:load", focusInvalidField)
document.addEventListener("turbo:render", focusInvalidField)
