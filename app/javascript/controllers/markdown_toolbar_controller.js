import { Controller } from "@hotwired/stimulus"

// Toolbar buttons that write markdown syntax into a textarea. Two button
// shapes: inline wraps the selection in prefix+suffix and unwraps if already
// wrapped ("**bold**"); block prepends a prefix to each selected line ("> ", "- ").
export default class extends Controller {
  static targets = ["field"]

  // execCommand (not direct `value` writes) preserves the browser's native
  // undo stack, so Ctrl+Z works after a toolbar button. Deprecated but still
  // the only API that does this.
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

  // Inserts the full link markdown and leaves the caret on the URL to fill in.
  link() {
    const field = this.fieldTarget
    const { selectionStart: from, selectionEnd: to } = field
    const selected = field.value.slice(from, to) || "text"

    this.write(`[${selected}](https://)`)
    field.setSelectionRange(from + selected.length + 3, field.selectionEnd - 1)
  }
}
