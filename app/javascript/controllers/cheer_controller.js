import { Controller } from "@hotwired/stimulus"
import { burst } from "sparks"
import { preload, yippee } from "sound"

export default class extends Controller {
  connect() {
    preload("yippee")
  }

  cheer() {
    burst(this.element, { tier: 3 })
    yippee()
  }
}
