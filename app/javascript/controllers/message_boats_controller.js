import { Controller } from "@hotwired/stimulus"

const SVG = "http://www.w3.org/2000/svg"

// Draws the message boats on the map water and shows one in a dialog. An area with more boats than
// places shows a window of them that moves on the clock, so every viewer sees the same boats.
export default class extends Controller {
  static targets = ["layer", "dialog", "author", "body", "like", "likes", "expires", "report", "reported", "remove"]
  static values = { boats: Object, places: Object, every: Number }

  connect() {
    // Parsed once: a like or report changes these objects, and a redraw must keep the change.
    this.boats = this.boatsValue
    this.draw()
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  draw() {
    clearTimeout(this.timer)
    const period = this.everyValue * 1000
    const turn = Math.floor(Date.now() / period)
    const marks = []
    let rotating = false
    for (const [area, boats] of Object.entries(this.boats)) {
      const places = this.placesValue[area] || []
      const over = boats.length > places.length
      rotating ||= over
      const start = over ? (turn * places.length) % boats.length : 0
      places.slice(0, boats.length).forEach((place, i) => marks.push(this.mark(boats[(start + i) % boats.length], place)))
    }
    this.layerTarget.replaceChildren(...marks)
    if (rotating) this.timer = setTimeout(() => this.draw(), period - (Date.now() % period) + 50)
  }

  mark(boat, [x, y]) {
    const group = document.createElementNS(SVG, "g")
    group.setAttribute("class", boat.mine ? "map-boat map-boat--mine" : "map-boat")
    group.setAttribute("transform", `translate(${x} ${y})`)
    group.setAttribute("role", "button")
    group.setAttribute("tabindex", "0")
    group.setAttribute("aria-label", `Message boat from ${boat.author}`)
    const use = document.createElementNS(SVG, "use")
    use.setAttribute("href", "#message-boat")
    const title = document.createElementNS(SVG, "title")
    title.textContent = boat.author
    group.append(title, use)
    group.addEventListener("click", () => this.open(boat))
    group.addEventListener("keydown", (event) => {
      if (event.key !== "Enter" && event.key !== " ") return
      event.preventDefault()
      this.open(boat)
    })
    return group
  }

  open(boat) {
    // A region panel is open: the boats take no clicks there, so they take no keys either.
    if (this.element.classList.contains("overview--region")) return
    this.boat = boat
    this.authorTarget.textContent = boat.author
    this.authorTarget.href = boat.profile
    this.bodyTarget.textContent = boat.body
    this.expiresTarget.textContent = `Sails until ${boat.sails_until}`
    this.likeTarget.disabled = boat.mine
    this.reportTarget.hidden = boat.mine || boat.reported
    this.reportedTarget.hidden = !boat.reported
    this.removeTarget.hidden = !boat.removable
    this.removeTarget.action = boat.url
    this.showLikes()
    this.dialogTarget.showModal()
  }

  async like() {
    const boat = this.boat
    const response = await this.send(`${boat.url}/like`, boat.liked ? "DELETE" : "POST")
    if (!response?.ok) return
    Object.assign(boat, await response.json())
    if (this.boat === boat) this.showLikes()
  }

  async report() {
    const boat = this.boat
    const response = await this.send(`${boat.url}/report`, "POST")
    if (!response?.ok) return
    boat.reported = true
    if (this.boat !== boat) return
    this.reportTarget.hidden = true
    this.reportedTarget.hidden = false
  }

  showLikes() {
    this.likesTarget.textContent = this.boat.likes
    this.likeTarget.setAttribute("aria-pressed", String(this.boat.liked))
    this.likeTarget.classList.toggle("key--gold", this.boat.liked)
    this.likeTarget.classList.toggle("key--secondary", !this.boat.liked)
  }

  send(url, method) {
    return fetch(url, {
      method,
      headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
    }).catch(() => null)
  }
}
