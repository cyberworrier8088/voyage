import { Controller } from "@hotwired/stimulus"

// The bar of buttons over a markdown box: each one writes the markdown for you
// rather than styling anything itself, so what is in the box is always the
// thing that gets posted.
//
// Two shapes of button. An inline one wraps the selection in a prefix and a
// suffix (`**bold**`), and pressing it again on a selection already wrapped
// unwraps it, which is what every editor with this bar does. A block one puts
// its prefix at the front of every selected line ("> ", "- ", "## ").
export default class extends Controller {
  static targets = ["field"]

  // `document.execCommand` rather than writing `value` directly: it is the one
  // way to change a textarea that leaves the browser's own undo stack intact,
  // so Ctrl+Z after pressing Bold puts the text back. Deprecated for years and
  // still the only thing that does this.
  write(text) {
    this.fieldTarget.focus()

    if (!document.execCommand("insertText", false, text)) {
      const { selectionStart: from, selectionEnd: to, value } = this.fieldTarget
      this.fieldTarget.value = value.slice(0, from) + text + value.slice(to)
      this.fieldTarget.selectionStart = this.fieldTarget.selectionEnd = from + text.length
    }

    this.fieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
  }

  inline(event) {
    const { prefix, suffix = event.params.prefix, placeholder = "text" } = event.params
    const field = this.fieldTarget
    const { selectionStart: from, selectionEnd: to } = field
    const selected = field.value.slice(from, to)

    // Already wrapped, either inside the selection or just outside it.
    if (selected.startsWith(prefix) && selected.endsWith(suffix) &&
        selected.length > prefix.length + suffix.length) {
      this.write(selected.slice(prefix.length, selected.length - suffix.length))
      return
    }

    const before = field.value.slice(Math.max(0, from - prefix.length), from)
    const after = field.value.slice(to, to + suffix.length)
    if (before === prefix && after === suffix) {
      field.setSelectionRange(from - prefix.length, to + suffix.length)
      this.write(selected)
      return
    }

    const body = selected || placeholder
    this.write(prefix + body + suffix)

    if (!selected) {
      field.setSelectionRange(from + prefix.length, from + prefix.length + body.length)
    }
  }

  block(event) {
    const { prefix } = event.params
    const field = this.fieldTarget
    const { selectionStart: from, selectionEnd: to } = field
    // Out to the line edges, so a caret sitting in the middle of a line still
    // marks that whole line rather than splitting it in two.
    const start = field.value.lastIndexOf("\n", from - 1) + 1
    const end = field.value.indexOf("\n", to)
    const stop = end === -1 ? field.value.length : end

    const lines = field.value.slice(start, stop).split("\n")
    const marked = lines.every((line) => line.startsWith(prefix))
    const written = lines
      .map((line) => (marked ? line.slice(prefix.length) : prefix + line))
      .join("\n")

    field.setSelectionRange(start, stop)
    this.write(written)
    // Caret at the end of what was marked rather than a selection over it: a
    // selection is what the next keystroke replaces, so leaving the line
    // highlighted meant typing after pressing Heading wiped the heading.
    field.setSelectionRange(start + written.length, start + written.length)
  }

  // A link is the one that wants two holes filled, so it goes in whole and
  // leaves the caret on the half you have to type.
  link() {
    const field = this.fieldTarget
    const { selectionStart: from, selectionEnd: to } = field
    const selected = field.value.slice(from, to) || "text"

    this.write(`[${selected}](https://)`)
    field.setSelectionRange(from + selected.length + 3, field.selectionEnd - 1)
  }
}
