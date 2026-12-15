import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, THEME_CHANGED, chosen, darkTheme, enabled, sampleFrame } from "settings"

const VERTEX = `
attribute vec2 position;
void main() { gl_Position = vec4(position, 0.0, 1.0); }
`

// Stylized water after halisavakis.com's "stylized water shader", with the distance to shore
// standing in for scene depth, plus A Short Hike's contour lines. Everything is sampled in map
// units so the water moves with the map when it zooms.
const FRAGMENT = `
#extension GL_OES_standard_derivatives : enable
precision highp float;
uniform float time;
uniform float height;
uniform vec2 origin;
uniform mat2 toMap;
uniform vec2 mapSize;
uniform sampler2D shore;
uniform float hasShore;
uniform float night;

const float PI = 3.14159265;
const vec3 INTERSECTION_COLOR = vec3(0.52, 0.84, 0.80);
const vec3 WATER_COLOR = vec3(0.16, 0.62, 0.69);
const vec3 FOG_COLOR = vec3(0.10, 0.40, 0.49);
const vec3 LINE_COLOR = vec3(0.56, 0.78, 0.84);
const vec3 FOAM_COLOR = vec3(0.96, 0.96, 0.92);
const vec3 NIGHT_TINT = vec3(0.45, 0.36, 0.5);
const float INTERSECTION_THRESHOLD = 0.16;
const float FOAM_LINES_SPEED = 0.35;
// shore.png extends this many map units past each map edge.
const float SHORE_PAD = 240.0;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float value = 0.0;
  float amplitude = 0.5;
  for (int i = 0; i < 3; i++) {
    value += amplitude * noise(p);
    p = p * 2.03 + vec2(3.1, 7.7);
    amplitude *= 0.5;
  }
  return value;
}

float bayer2(vec2 a) {
  a = floor(a);
  return fract(dot(a, vec2(0.5, a.y * 0.75)));
}

float bayer4(vec2 a) {
  return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

void main() {
  vec2 screen = vec2(gl_FragCoord.x, height - gl_FragCoord.y);
  vec2 map = toMap * (screen - origin);
  float t = time;

  vec2 warp = vec2(noise(map / 70.0 + t * vec2(0.05, 0.02)),
                   noise(map / 70.0 + vec2(5.2, 1.3) - t * vec2(0.03, 0.04))) - 0.5;
  vec2 m = map + warp * 14.0;

  vec2 uv = (map + warp * 3.0 + SHORE_PAD) / (mapSize + 2.0 * SHORE_PAD);
  float depth = 1.0;
  if (hasShore > 0.5 && uv == clamp(uv, 0.0, 1.0)) depth = texture2D(shore, uv).r;

  float intersectionDiff = step(INTERSECTION_THRESHOLD, depth);
  float dither = bayer4(gl_FragCoord.xy);
  float fogDiff = floor(smoothstep(0.2, 0.6, depth) * 2.0 + dither) / 2.0;
  vec3 color = mix(mix(INTERSECTION_COLOR, WATER_COLOR, intersectionDiff), FOG_COLOR, fogDiff);

  vec2 ground = vec2(m.x, m.y * 2.2);
  float contour = depth * 4.0 + fbm(ground / 420.0 + t * vec2(0.012, 0.004)) * 3.5 - t * 0.04;
  float edge = abs(fract(contour) - 0.5);
  float width = fwidth(contour);
  float line = step(edge, width * 0.6);
  color = mix(color, LINE_COLOR, line * mix(0.45, 0.2, fogDiff) * intersectionDiff);

  float foamDiff = clamp(depth / INTERSECTION_THRESHOLD, 0.0, 1.0);
  float foamTex = 0.1 + 0.2 * noise(m / 10.0 + t * vec2(0.3, 0.1));
  float foam = step(foamDiff - clamp(sin((foamDiff - t * FOAM_LINES_SPEED) * 8.0 * PI), 0.0, 1.0) * (1.0 - foamDiff), foamTex);
  color = mix(color, FOAM_COLOR, foam);

  vec2 frame = gl_FragCoord.xy / vec2(height * 4.0 / 3.0, height) - 0.5;
  color *= 1.0 - 0.28 * floor(smoothstep(0.35, 0.85, length(frame)) * 3.0 + dither) / 3.0;

  color = mix(color, color * NIGHT_TINT, night);
  gl_FragColor = vec4(color, 1.0);
}
`

// CSS pixels per water pixel; the canvas is upscaled without smoothing.
const PIXEL_SIZE = 4
// The waves move slowly enough that 30fps looks the same as 60; a moving map is still drawn every frame.
const FRAME_MS = 1000 / 30
const LOW_PIXEL_SIZE = 8
const LOW_FRAME_MS = 1000 / 15
const MOVE_MS = 1200

export default class extends Controller {
  static targets = ["map"]
  static values = { shore: String, width: Number, height: Number }

  connect() {
    this.element.querySelectorAll(":scope > .map-water").forEach((canvas) => canvas.remove())

    this.canvas = document.createElement("canvas")
    this.canvas.className = "map-water"
    this.canvas.setAttribute("aria-hidden", "true")
    this.gl = this.canvas.getContext("webgl", { antialias: false, alpha: false, powerPreference: "low-power" })
    if (!this.gl || !this.gl.getExtension("OES_standard_derivatives") || !this.#compile()) {
      this.gl = null
      return
    }

    this.element.prepend(this.canvas)
    this.element.classList.add("has-water")
    this.start = performance.now()
    this.drawn = 0
    this.movingUntil = 0
    this.visible = true
    this.#loadShore()

    this.resize = new ResizeObserver(() => this.#fit())
    this.resize.observe(this.element)
    this.intersection = new IntersectionObserver(([entry]) => {
      this.visible = entry.isIntersecting
      this.#schedule()
    })
    this.intersection.observe(this.element)

    this.onChange = () => {
      if (chosen(SETTINGS.lowWater) !== this.low) this.#fit()
      else this.#schedule()
    }
    window.addEventListener(SETTINGS_CHANGED, this.onChange)
    this.night = darkTheme()
    this.onTheme = () => {
      this.night = darkTheme()
      if (!this.#animating()) this.#draw()
    }
    window.addEventListener(THEME_CHANGED, this.onTheme)
    document.addEventListener("visibilitychange", this.onChange)
    // A zoom glide moves the map, so a still frame is redrawn until it settles.
    // transitionrun bubbles from every control on the stage; only the map's own transform moves the water.
    this.onMove = (event) => {
      if (event.type === "transitionrun" && !this.#movesMap(event)) return
      this.#follow()
    }
    this.element.addEventListener("transitionrun", this.onMove)
    this.element.addEventListener("map-zoom:frame", this.onMove)

    this.#fit()
  }

  disconnect() {
    if (!this.gl) return

    cancelAnimationFrame(this.frame)
    cancelAnimationFrame(this.following)
    this.resize.disconnect()
    this.intersection.disconnect()
    window.removeEventListener(SETTINGS_CHANGED, this.onChange)
    window.removeEventListener(THEME_CHANGED, this.onTheme)
    document.removeEventListener("visibilitychange", this.onChange)
    this.element.removeEventListener("transitionrun", this.onMove)
    this.element.removeEventListener("map-zoom:frame", this.onMove)
    // Browsers cap live WebGL contexts, and Turbo visits would otherwise pile them up.
    this.gl.getExtension("WEBGL_lose_context")?.loseContext()
    this.gl = null
    this.canvas.remove()
    this.element.classList.remove("has-water")
  }

  #compile() {
    const gl = this.gl
    const program = gl.createProgram()
    for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
      const shader = gl.createShader(type)
      gl.shaderSource(shader, source)
      gl.compileShader(shader)
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) return false
      gl.attachShader(program, shader)
    }
    gl.linkProgram(program)
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return false

    gl.useProgram(program)
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer())
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW)
    const position = gl.getAttribLocation(program, "position")
    gl.enableVertexAttribArray(position)
    gl.vertexAttribPointer(position, 2, gl.FLOAT, false, 0, 0)
    this.uniforms = Object.fromEntries(["time", "height", "origin", "toMap", "mapSize", "shore", "hasShore", "night"]
      .map((name) => [name, gl.getUniformLocation(program, name)]))
    return true
  }

  #loadShore() {
    if (!this.shoreValue) return
    const image = new Image()
    image.onload = () => {
      const gl = this.gl
      if (!gl) return
      gl.bindTexture(gl.TEXTURE_2D, gl.createTexture())
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.LUMINANCE, gl.LUMINANCE, gl.UNSIGNED_BYTE, image)
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
      this.shoreReady = true
      this.#draw()
    }
    image.src = this.shoreValue
  }

  #fit() {
    this.low = chosen(SETTINGS.lowWater)
    this.scale = 1 / (this.low ? LOW_PIXEL_SIZE : PIXEL_SIZE)
    this.canvas.width = Math.max(1, Math.round(this.element.clientWidth * this.scale))
    this.canvas.height = Math.max(1, Math.round(this.element.clientHeight * this.scale))
    this.gl.viewport(0, 0, this.canvas.width, this.canvas.height)
    this.element.style.setProperty("--map-pixel-x", `${this.element.clientWidth / this.canvas.width}px`)
    this.element.style.setProperty("--map-pixel-y", `${this.element.clientHeight / this.canvas.height}px`)
    this.#draw()
    this.#schedule()
  }

  #animating() {
    return this.visible && !document.hidden && enabled(SETTINGS.transitions) && !chosen(SETTINGS.reduced)
  }

  #schedule() {
    cancelAnimationFrame(this.frame)
    if (!this.#animating()) return

    this.frame = requestAnimationFrame((now) => {
      sampleFrame(now)
      // Small slack so a 60Hz frame landing a hair early still counts as two frames.
      if (now < this.movingUntil || now - this.drawn >= (this.low ? LOW_FRAME_MS : FRAME_MS) - 2) {
        this.drawn = now
        this.#draw(true)
      }
      this.#schedule()
    })
  }

  #movesMap({ target, propertyName }) {
    return propertyName === "transform" && (target === this.mapTarget || target === this.mapTarget.parentElement)
  }

  #follow() {
    if (this.#animating()) {
      this.movingUntil = performance.now() + MOVE_MS
      return
    }
    const until = performance.now() + MOVE_MS
    const step = () => {
      this.#draw()
      if (performance.now() < until) this.following = requestAnimationFrame(step)
    }
    cancelAnimationFrame(this.following)
    step()
  }

  // The 3D island view is a rotated, tilted map; while it's open the water takes its ground projection.
  island({ detail }) {
    this.ground = detail.project ? detail.ground : null
    if (!this.gl) return
    if (this.#animating()) this.movingUntil = performance.now() + 100
    else this.#draw()
  }

  // Map units to page pixels, x' = a x + c y + e, y' = b x + d y + f. Without the island view it's
  // read from the SVG's live box so glides are followed.
  #mapToPage() {
    if (this.ground) return this.ground
    const svg = this.mapTarget
    const [vx, vy, vw, vh] = svg.getAttribute("viewBox").split(" ").map(Number)
    const box = svg.getBoundingClientRect()
    const s = Math.min(box.width / vw, box.height / vh)
    return {
      a: s, b: 0, c: 0, d: s,
      e: box.left + (box.width - vw * s) / 2 - vx * s,
      f: box.top + (box.height - vh * s) / 2 - vy * s
    }
  }

  // The canvas pixel of map unit 0,0, and the column-major matrix taking canvas pixels to map units.
  #view() {
    const { a, b, c, d, e, f } = this.#mapToPage()
    const stage = this.canvas.getBoundingClientRect()
    const det = (a * d - b * c) * this.scale
    return {
      origin: [(e - stage.left) * this.scale, (f - stage.top) * this.scale],
      toMap: [d / det, -b / det, -c / det, a / det]
    }
  }

  #draw(advance = false) {
    const gl = this.gl
    const u = this.uniforms
    // Still water is redrawn when the map moves; its waves stay where they stopped.
    if (this.clock === undefined || advance) this.clock = (performance.now() - this.start) / 1000
    gl.uniform1f(u.time, this.clock)
    gl.uniform1f(u.height, this.canvas.height)
    const { origin, toMap } = this.#view()
    gl.uniform2f(u.origin, ...origin)
    gl.uniformMatrix2fv(u.toMap, false, toMap)
    gl.uniform2f(u.mapSize, this.widthValue, this.heightValue)
    gl.uniform1i(u.shore, 0)
    gl.uniform1f(u.hasShore, this.shoreReady ? 1 : 0)
    gl.uniform1f(u.night, this.night ? 1 : 0)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }
}
