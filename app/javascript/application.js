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

// Turbo swaps only <body>, so <html data-theme> has to follow the incoming page's forced theme or the cookie.
document.addEventListener("turbo:before-render", ({ detail }) => {
  const incoming = detail.newBody.ownerDocument.documentElement
  const theme = incoming.dataset.themeForced || document.cookie.match(/(?:^|; )theme=(light|dark)(?:;|$)/)?.[1]
  if (theme) {
    document.documentElement.dataset.theme = theme
  } else {
    document.documentElement.removeAttribute("data-theme")
  }
})

document.addEventListener("turbo:load", focusInvalidField)
document.addEventListener("turbo:render", focusInvalidField)
