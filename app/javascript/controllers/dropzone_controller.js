import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.scope = this.element.form || document
    this.depth = 0
    this.onDragEnter = (event) => this.#dragEnter(event)
    this.onDragOver = (event) => this.#dragOver(event)
    this.onDragLeave = (event) => this.#dragLeave(event)
    this.onDrop = (event) => this.#drop(event)
    this.onPaste = (event) => this.#paste(event)

    this.scope.addEventListener("dragenter", this.onDragEnter)
    this.scope.addEventListener("dragover", this.onDragOver)
    this.scope.addEventListener("dragleave", this.onDragLeave)
    this.scope.addEventListener("drop", this.onDrop)
    this.scope.addEventListener("paste", this.onPaste)
  }

  disconnect() {
    this.scope.removeEventListener("dragenter", this.onDragEnter)
    this.scope.removeEventListener("dragover", this.onDragOver)
    this.scope.removeEventListener("dragleave", this.onDragLeave)
    this.scope.removeEventListener("drop", this.onDrop)
    this.scope.removeEventListener("paste", this.onPaste)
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
    const files = Array.from(event.clipboardData?.files || [])
    if (this.#assign(files)) event.preventDefault()
  }

  #assign(files) {
    const accepted = files.filter((file) => this.#accepts(file))
    if (accepted.length === 0) return false

    const transfer = new DataTransfer()
    const chosen = this.element.multiple ? accepted : accepted.slice(0, 1)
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
