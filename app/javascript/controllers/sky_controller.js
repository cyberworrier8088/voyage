import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, chosen, enabled } from "settings"

const VERTEX = `
attribute vec2 position;
void main() { gl_Position = vec4(position, 0.0, 1.0); }
`

const FRAGMENT = `
precision mediump float;
uniform vec2 resolution;
uniform float time;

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
  for (int i = 0; i < 5; i++) {
    value += amplitude * noise(p);
    p = p * 2.03 + vec2(1.7, 9.2);
    amplitude *= 0.5;
  }
  return value;
}

void main() {
  vec2 uv = gl_FragCoord.xy / resolution;
  vec2 p = vec2(uv.x * resolution.x / resolution.y, uv.y);
  float t = time * 0.04;

  vec3 color = mix(vec3(0.137, 0.075, 0.224), vec3(0.05, 0.03, 0.09), uv.y);

  vec2 warp = vec2(fbm(p * 1.5 + t), fbm(p * 1.5 - t + 3.1));
  float band = fbm(vec2(p.x * 1.2 + warp.x * 1.5 + t * 2.0, p.y * 0.6 + warp.y));
  float curtain = smoothstep(0.3, 0.7, band) * smoothstep(0.1, 0.5, uv.y) * (1.0 - smoothstep(0.85, 1.0, uv.y));
  float rays = 0.55 + 0.45 * noise(vec2(p.x * 18.0 + warp.x * 4.0, t * 3.0));
  vec3 aurora = mix(vec3(0.43, 0.89, 0.90), vec3(0.64, 0.28, 0.64), smoothstep(0.3, 0.8, uv.y + warp.x * 0.4 - 0.2));
  color += aurora * curtain * rays * 0.6;

  vec2 grid = p * 40.0;
  vec2 cell = floor(grid);
  float h = hash(cell);
  if (h > 0.96) {
    vec2 offset = vec2(hash(cell + 1.0), hash(cell + 2.0)) - 0.5;
    float d = length(fract(grid) - 0.5 - offset * 0.6);
    float twinkle = 0.5 + 0.5 * sin(time * (1.0 + h * 3.0) + h * 50.0);
    color += smoothstep(0.12, 0.0, d) * (0.35 + 0.65 * twinkle) * (1.0 - curtain * 0.6);
  }

  vec2 edge = uv - 0.5;
  color *= 1.0 - dot(edge, edge) * 0.6;
  gl_FragColor = vec4(color, 1.0);
}
`

export default class extends Controller {
  connect() {
    // Turbo's snapshot cache keeps the old canvas in restored pages.
    this.element.querySelectorAll(":scope > .circuit-sky__canvas").forEach((canvas) => canvas.remove())
    this.element.classList.remove("has-shader")

    this.canvas = document.createElement("canvas")
    this.canvas.className = "circuit-sky__canvas"
    this.canvas.setAttribute("aria-hidden", "true")
    this.gl = this.canvas.getContext("webgl", { antialias: false, alpha: false, powerPreference: "low-power" })
    if (!this.gl || !this.#compile()) {
      this.gl = null
      return
    }

    this.element.prepend(this.canvas)
    this.element.classList.add("has-shader")
    this.start = performance.now()
    this.visible = true

    this.resize = new ResizeObserver(() => this.#fit())
    this.resize.observe(this.element)
    this.intersection = new IntersectionObserver(([entry]) => {
      this.visible = entry.isIntersecting
      this.#schedule()
    })
    this.intersection.observe(this.element)

    this.onChange = () => this.#schedule()
    window.addEventListener(SETTINGS_CHANGED, this.onChange)
    document.addEventListener("visibilitychange", this.onChange)

    this.#fit()
  }

  disconnect() {
    if (!this.gl) return

    cancelAnimationFrame(this.frame)
    this.resize.disconnect()
    this.intersection.disconnect()
    window.removeEventListener(SETTINGS_CHANGED, this.onChange)
    document.removeEventListener("visibilitychange", this.onChange)
    // Browsers cap live WebGL contexts, and Turbo visits would otherwise pile them up.
    this.gl.getExtension("WEBGL_lose_context")?.loseContext()
    this.canvas.remove()
    this.element.classList.remove("has-shader")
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
    this.resolution = gl.getUniformLocation(program, "resolution")
    this.time = gl.getUniformLocation(program, "time")
    return true
  }

  #fit() {
    const scale = Math.min(window.devicePixelRatio || 1, 1.5)
    this.canvas.width = Math.max(1, Math.round(this.element.clientWidth * scale))
    this.canvas.height = Math.max(1, Math.round(this.element.clientHeight * scale))
    this.gl.viewport(0, 0, this.canvas.width, this.canvas.height)
    this.#draw()
    this.#schedule()
  }

  #animating() {
    return this.visible && !document.hidden && enabled(SETTINGS.transitions) && !chosen(SETTINGS.reduced)
  }

  #schedule() {
    cancelAnimationFrame(this.frame)
    if (!this.#animating()) return

    this.frame = requestAnimationFrame(() => {
      this.#draw()
      this.#schedule()
    })
  }

  #draw() {
    const gl = this.gl
    gl.uniform2f(this.resolution, this.canvas.width, this.canvas.height)
    gl.uniform1f(this.time, (performance.now() - this.start) / 1000)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }
}
