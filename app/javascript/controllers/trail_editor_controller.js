import { Controller } from "@hotwired/stimulus"

// A step's column decides its path and its place in the trail, so positions and path keys are rewritten
// from the DOM after every drag, move, add or remove. The selected node's fields are moved into the
// inspector; they stay inside the form, so every step still submits.
export default class extends Controller {
  static targets = ["list", "path", "paths", "step", "afterLane", "stepTemplate", "prizeTemplate", "pathTemplate", "problems",
    "inspector", "empty", "addForkButton", "addPathButton"]

  initialize() {
    this.sortable = import("sortablejs").then((module) => module.default)
  }

  connect() {
    this.refresh()
    const failed = [...this.pathTargets, ...this.stepTargets].find((node) => node.dataset.hasErrors === "true")
    if (failed) this.show(failed)
  }

  fieldsOf(node) {
    return node.fields ??= node.querySelector(":scope > .trail-inspector__fields")
  }

  // Required fields of an unselected node are hidden, so the browser can't focus them on submit.
  reveal(event) {
    if (this.revealing) return
    const node = [...this.stepTargets, ...this.pathTargets].find((n) => this.fieldsOf(n).contains(event.target))
    if (!node) return
    this.revealing = true
    requestAnimationFrame(() => { this.revealing = false })
    if (node !== this.selected) this.show(node)
  }

  listTargetConnected(list) {
    this.sortable.then((Sortable) => {
      list.sorter = Sortable.create(list, {
        group: "trail-steps",
        draggable: ".trail-step",
        handle: ".trail-node",
        animation: 150,
        onEnd: () => this.changed()
      })
    })
  }

  listTargetDisconnected(list) {
    list.sorter?.destroy()
  }

  select(event) {
    this.show(event.currentTarget.closest(".trail-step, .trail-branch"))
  }

  show(node) {
    this.hide()
    this.selected = node
    node.classList.add("is-selected")
    const fields = this.fieldsOf(node)
    fields.hidden = false
    this.inspectorTarget.append(fields)
    this.emptyTarget.hidden = true
  }

  hide() {
    if (!this.selected) return
    this.selected.classList.remove("is-selected")
    this.selected.fields.hidden = true
    if (this.selected.isConnected) this.selected.append(this.selected.fields)
    else this.selected.fields.remove()
    this.selected = null
    this.emptyTarget.hidden = false
  }

  addStep(event) {
    const list = event.currentTarget.closest(".trail-segment, .trail-branch")
      .querySelector(":scope > [data-trail-editor-target~='list']")
    const template = event.params.template === "prize" ? this.prizeTemplateTarget : this.stepTemplateTarget
    list.insertAdjacentHTML("beforeend", this.fromTemplate(template))
    this.changed()
    this.show(list.lastElementChild)
    this.selected.fields.querySelector("select")?.focus()
  }

  addPath() {
    const count = this.visible(this.pathTargets).length === 0 ? 2 : 1
    for (let i = 0; i < count; i++) {
      this.pathsTarget.insertAdjacentHTML("beforeend", this.fromTemplate(this.pathTemplateTarget))
    }
    this.changed()
    this.show(this.pathsTarget.children[this.pathsTarget.children.length - count])
    this.selected.fields.querySelector("input[type=text]")?.focus()
  }

  removeStep() {
    const step = this.selected
    this.hide()
    this.discard(step)
    this.changed()
  }

  removePath() {
    const path = this.selected
    const steps = this.visible(path.querySelectorAll(".trail-step"))
    if (steps.length && !confirm(`Delete this path and its ${steps.length} ${steps.length === 1 ? "step" : "steps"}?`)) return

    this.hide()
    steps.forEach((step) => this.discard(step))
    this.discard(path)
    this.changed()
  }

  moveUp(event) {
    this.move(event, -1)
  }

  moveDown(event) {
    this.move(event, 1)
  }

  // Moving past the end of a column continues into the next column, so every column is reachable by keyboard.
  move(event, delta) {
    const step = this.selected
    const lists = this.lists()
    const list = step.parentElement
    const steps = this.visible(list.children)
    const neighbour = steps[steps.indexOf(step) + delta]

    if (neighbour) {
      delta < 0 ? neighbour.before(step) : neighbour.after(step)
    } else {
      const next = lists[lists.indexOf(list) + delta]
      if (!next) return
      delta < 0 ? next.append(step) : next.prepend(step)
    }
    event.currentTarget.focus()
    this.changed()
  }

  changed() {
    this.refresh()
    this.element.dispatchEvent(new Event("change", { bubbles: true }))
  }

  refresh() {
    const paths = this.visible(this.pathTargets)
    const [before, ...rest] = this.listTargets
    const after = rest.at(-1)
    this.afterLaneTarget.hidden = paths.length === 0
    this.addForkButtonTarget.hidden = paths.length > 0
    this.addPathButtonTarget.hidden = paths.length === 0
    if (paths.length === 0) before.append(...after.children)

    paths.forEach((path, index) => {
      path.querySelector(":scope > [data-trail-editor-position]").value = index + 1
      const name = this.fieldsOf(path).querySelector("input[name$='[name]']").value.trim()
      path.querySelector("[data-trail-editor-title]").textContent = name || "Unnamed path"
    })

    let position = 0
    let number = 0
    this.lists().forEach((list) => {
      this.visible(list.children).forEach((step) => {
        position += 1
        step.querySelector("[data-trail-editor-position]").value = position
        step.querySelector("[data-trail-editor-path-key]").value = list.dataset.pathKey
        if (step.dataset.prize === "true") {
          this.summarisePrize(step)
        } else {
          step.querySelector("[data-trail-editor-number]").textContent = ++number
          this.summarise(step)
        }
      })
    })

    this.showProblems(paths)
  }

  summarisePrize(step) {
    const fields = this.fieldsOf(step)
    const names = [...fields.querySelectorAll("select")]
      .filter((select) => select.value)
      .map((select) => select.selectedOptions[0].text)
    for (const name of ["coins", "gems"]) {
      const amount = Number(fields.querySelector(`input[name$='[${name}]']`).value)
      if (amount > 0) names.push(`${amount} ${name}`)
    }
    step.querySelector("[data-trail-editor-title]").textContent =
      new Intl.ListFormat("en", { type: "conjunction" }).format(names) || "Empty prize"
    step.querySelector("[data-trail-editor-kind]").textContent = "Prize"
  }

  summarise(step) {
    const fields = this.fieldsOf(step)
    const kind = fields.querySelector("select[name$='[kind]']")
    const times = Number(fields.querySelector("input[name$='[requirement]']").value)
    const title = fields.querySelector("input[name$='[descriptor]']").value.trim()
    step.querySelector("[data-trail-editor-title]").textContent = title || "Untitled step"
    step.querySelector("[data-trail-editor-kind]").textContent =
      kind.value ? `${kind.selectedOptions[0].text}${times > 1 ? ` ×${times}` : ""}` : ""
    const circuitSize = fields.querySelector("[data-trail-editor-circuit-size]")
    circuitSize.hidden = kind.value !== "circuit_streak"
    circuitSize.querySelectorAll("input").forEach((input) => { input.disabled = circuitSize.hidden })
  }

  showProblems(paths) {
    const ships = (list) => this.visible(list.children)
      .filter((step) => this.fieldsOf(step).querySelector("[name$='[kind]']").value === "ship_project").length
    const lists = this.lists()
    const shared = ships(lists[0]) + (paths.length ? ships(lists.at(-1)) : 0)
    const pathLists = paths.map((path) => path.querySelector(":scope > [data-trail-editor-target~='list']"))
    const fewest = shared + (pathLists.length ? Math.min(...pathLists.map(ships)) : 0)

    const problems = []
    if (paths.length === 1) problems.push("A fork needs at least two paths.")
    if (fewest < 2) problems.push("Every route needs at least two ship-a-project steps.")
    if (this.visible(this.stepTargets).some((step) => step.dataset.prize === "true" &&
      step.querySelector("[data-trail-editor-title]").textContent === "Empty prize")) {
      problems.push("A prize has nothing in it.")
    }
    paths.forEach((path, index) => {
      if (this.visible(pathLists[index].children).length) return
      problems.push(`${path.querySelector("[data-trail-editor-title]").textContent} has no steps.`)
    })

    this.problemsTarget.replaceChildren(...problems.map((text) => Object.assign(document.createElement("li"), { textContent: text })))
    this.problemsTarget.hidden = problems.length === 0
  }

  lists() {
    return this.listTargets.filter((list) => !list.closest("[hidden]"))
  }

  visible(elements) {
    return [...elements].filter((element) => element.matches(".trail-step, .trail-branch") && !element.hidden)
  }

  discard(element) {
    if (element.dataset.newRecord === "true") {
      element.remove()
    } else {
      element.querySelector("input[name$='[_destroy]']").value = "1"
      element.hidden = true
    }
  }

  fromTemplate(template) {
    return template.innerHTML.replaceAll("NEW_RECORD", `${Date.now()}${Math.floor(Math.random() * 1000)}`)
  }
}
