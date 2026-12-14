import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static targets = ["field", "media", "previewDialog", "previewFrame"]
  static values = { url: String, mediaUrl: String, previewUrl: String, delay: { type: Number, default: 800 } }

  connect() {
    this.saved = this.snapshot()
    this.element.addEventListener("input", this.schedule)
    this.element.addEventListener("change", this.upload)
    this.element.addEventListener("lapse-picker:applied", this.lapseApplied)
    this.element.addEventListener("submit", this.holdSubmit)
    this.element.addEventListener("turbo:submit-end", this.resumeAfterFailure)
    document.addEventListener("visibilitychange", this.flushWhenHidden)
    window.addEventListener("pagehide", this.flush)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.element.removeEventListener("input", this.schedule)
    this.element.removeEventListener("change", this.upload)
    this.element.removeEventListener("lapse-picker:applied", this.lapseApplied)
    this.element.removeEventListener("submit", this.holdSubmit)
    this.element.removeEventListener("turbo:submit-end", this.resumeAfterFailure)
    document.removeEventListener("visibilitychange", this.flushWhenHidden)
    window.removeEventListener("pagehide", this.flush)
  }

  schedule = () => {
    if (this.submitting) return

    clearTimeout(this.timer)
    this.timer = setTimeout(this.flush, this.delayValue)
  }

  flushWhenHidden = () => {
    if (document.visibilityState === "hidden") this.flush()
  }

  flush = () => {
    clearTimeout(this.timer)
    if (this.submitting) return

    const values = this.snapshot()
    if (values === this.saved) return

    this.saved = values
    const body = new FormData()
    this.fieldTargets.forEach((field) => body.append(field.name, field.value))
    if (this.lapseIds) {
      body.append("devlog[lapse_ids][]", "")
      this.lapseIds.forEach((id) => body.append("devlog[lapse_ids][]", id))
    }
    this.inFlight = fetch(this.urlValue, {
      method: "PATCH",
      body,
      keepalive: true,
      headers: { "X-CSRF-Token": this.#csrfToken() }
    }).then((response) => { if (!response.ok) this.saved = null })
      .catch(() => { this.saved = null })
  }

  // Ticked boxes count only once the picker applies them, since closing it without applying restores them.
  lapseApplied = (event) => {
    const boxes = event.target.querySelectorAll("input[type=checkbox][name='devlog[lapse_ids][]']:checked")
    this.lapseIds = Array.from(boxes, (box) => box.value)
    this.flush()
  }

  // Files that fail to upload stay in the input, so the post still sends them.
  upload = (event) => {
    if (!this.hasMediaUrlValue || !this.hasMediaTarget || event.target !== this.mediaTarget) return

    const sent = this.mediaTarget.files
    if (sent.length === 0) return

    const body = new FormData()
    Array.from(sent).forEach((file) => body.append("media[]", file))
    this.uploading = this.#streamRequest(this.mediaUrlValue, { method: "POST", body }).then((ok) => {
      if (!ok || this.mediaTarget.files !== sent) return

      this.mediaTarget.value = ""
      this.mediaTarget.dispatchEvent(new Event("change", { bubbles: true }))
    })
  }

  removeMedia(event) {
    this.#streamRequest(event.currentTarget.dataset.url, { method: "DELETE" })
  }

  // The preview is rendered from the saved draft, so it waits for the save and any upload to finish.
  preview() {
    this.flush()
    const frame = this.previewFrameTarget
    const loading = document.createElement("p")
    loading.className = "text-sm text-ink-500"
    loading.textContent = "Loading…"
    frame.replaceChildren(loading)
    this.previewDialogTarget.showModal()
    Promise.allSettled([this.inFlight, this.uploading].filter(Boolean)).then(() => {
      if (frame.getAttribute("src")) frame.reload()
      else frame.src = this.previewUrlValue
    })
  }

  // A save or upload still in flight could recreate the draft after the post deletes it, so the post waits for it.
  holdSubmit = (event) => {
    clearTimeout(this.timer)
    const pending = [this.inFlight, this.uploading].filter(Boolean)
    if (this.submitting || pending.length === 0) {
      this.submitting = true
      return
    }

    event.preventDefault()
    event.stopImmediatePropagation()
    const submitter = event.submitter
    Promise.allSettled(pending).finally(() => {
      this.inFlight = null
      this.uploading = null
      this.submitting = true
      this.element.requestSubmit(submitter)
    })
  }

  resumeAfterFailure = (event) => {
    if (!event.detail?.success) this.submitting = false
  }

  snapshot() {
    return JSON.stringify([this.fieldTargets.map((field) => field.value), this.lapseIds ?? null])
  }

  #streamRequest(url, options) {
    return fetch(url, {
      ...options,
      headers: { "X-CSRF-Token": this.#csrfToken(), Accept: "text/vnd.turbo-stream.html" }
    }).then(async (response) => {
      if (response.headers.get("Content-Type")?.includes("turbo-stream")) {
        Turbo.renderStreamMessage(await response.text())
      }
      return response.ok
    }).catch(() => false)
  }

  #csrfToken() {
    return document.querySelector("meta[name=csrf-token]")?.content
  }
}
