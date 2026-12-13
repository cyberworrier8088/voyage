import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.area = this.element.form || document
    this.depth = 0
    this.onDragEnter = (event) => this.#dragEnter(event)
    this.onDragOver = (event) => this.#dragOver(event)
    this.onDragLeave = (event) => this.#dragLeave(event)
    this.onDrop = (event) => this.#drop(event)
    this.onPaste = (event) => this.#paste(event)

    this.area.addEventListener("dragenter", this.onDragEnter)
    this.area.addEventListener("dragover", this.onDragOver)
    this.area.addEventListener("dragleave", this.onDragLeave)
    this.area.addEventListener("drop", this.onDrop)
    document.addEventListener("paste", this.onPaste)
  }

  disconnect() {
    this.area.removeEventListener("dragenter", this.onDragEnter)
    this.area.removeEventListener("dragover", this.onDragOver)
    this.area.removeEventListener("dragleave", this.onDragLeave)
    this.area.removeEventListener("drop", this.onDrop)
    document.removeEventListener("paste", this.onPaste)
  }

  #dragEnter(event) {
    if (!this.#hasFiles(event.dataTransfer)) return

    event.preventDefault()
    this.depth += 1
    this.element.classList.add("is-dragover")
  }

  #dragOver(event) {
    if (!this.#hasFiles(event.dataTransfer)) return

    event.preventDefault()
    event.dataTransfer.dropEffect = "copy"
  }

  #dragLeave(event) {
    if (!this.#hasFiles(event.dataTransfer)) return

    this.depth = Math.max(0, this.depth - 1)
    if (this.depth === 0) this.element.classList.remove("is-dragover")
  }

  #drop(event) {
    this.depth = 0
    this.element.classList.remove("is-dragover")
    if (!this.#hasFiles(event.dataTransfer)) return

    event.preventDefault()
    this.#assign(Array.from(event.dataTransfer.files))
  }

  #paste(event) {
    if (event.defaultPrevented || !this.#takesPaste(event.target)) return
    // Office apps put a picture of the copied text on the clipboard alongside the text itself.
    if (this.#isTextField(event.target) && event.clipboardData?.types.includes("text/plain")) return
    // A paste aimed at a text field mustn't silently replace a file already chosen here, or fall through to
    // another file input in the same form.
    if (this.#isTextField(event.target) && !this.element.multiple && this.element.files.length > 0) {
      event.preventDefault()
      return
    }

    if (this.#assign(this.#clipboardFiles(event.clipboardData))) event.preventDefault()
  }

  #takesPaste(target) {
    if (this.element.matches(":disabled")) return false
    if (this.area.contains(target)) return true
    if (target.closest?.("form")) return false

    return document.querySelectorAll("input[type=file][data-controller~=dropzone]:enabled").length === 1
  }

  #isTextField(target) {
    return target.isContentEditable || target.matches?.("textarea, input:not([type=file])")
  }

  #clipboardFiles(data) {
    if (!data) return []
    if (data.files.length > 0) return Array.from(data.files)

    return Array.from(data.items || [])
      .filter((item) => item.kind === "file")
      .map((item) => item.getAsFile())
      .filter(Boolean)
  }

  #assign(files) {
    const accepted = files.filter((file) => this.#accepts(file))
    if (accepted.length === 0) return false

    const transfer = new DataTransfer()
    const current = Array.from(this.element.files)
    const key = (file) => `${file.name}:${file.size}:${file.lastModified}`
    const added = accepted.filter((file) => !current.some((existing) => key(existing) === key(file)))
    const chosen = this.element.multiple ? [ ...current, ...added ] : accepted.slice(0, 1)
    chosen.forEach((file) => transfer.items.add(file))
    this.element.files = transfer.files
    this.element.dispatchEvent(new Event("input", { bubbles: true }))
    this.element.dispatchEvent(new Event("change", { bubbles: true }))
    return true
  }

  #accepts(file) {
    const accept = this.element.accept.split(",").map((type) => type.trim()).filter(Boolean)
    if (accept.length === 0) return true

    return accept.some((type) => {
      if (type.startsWith(".")) return file.name.toLowerCase().endsWith(type.toLowerCase())
      if (type.endsWith("/*")) return file.type.startsWith(type.slice(0, -1))
      return file.type === type
    })
  }

  #hasFiles(transfer) {
    return Array.from(transfer?.types || []).includes("Files")
  }
}
