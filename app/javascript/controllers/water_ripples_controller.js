import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"

const RIPPLE_COUNT = 8

const VERTEX = `
attribute vec2 position;
void main() { gl_Position = vec4(position, 0.0, 1.0); }
`

// Same palette and contour lines as water_controller.js, without a shore map; pointer positions add
// expanding rings. Positions are in CSS pixels.
const FRAGMENT = `
#extension GL_OES_standard_derivatives : enable
precision highp float;
uniform float time;
uniform vec2 size;
uniform float scale;
uniform vec3 ripples[${RIPPLE_COUNT}];

const float PI = 3.14159265;
const vec3 SHALLOW_COLOR = vec3(0.56, 0.82, 0.78);
const vec3 WATER_COLOR = vec3(0.18, 0.54, 0.59);
const vec3 FOG_COLOR = vec3(0.11, 0.29, 0.35);
const vec3 LINE_COLOR = vec3(0.58, 0.75, 0.80);
const vec3 FOAM_COLOR = vec3(0.96, 0.96, 0.92);
const float RIPPLE_LIFE = 2.6;
const float RIPPLE_SPEED = 90.0;
const float RIPPLE_WIDTH = 10.0;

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
  vec2 p = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y) / scale;
  float t = time;
  float dither = bayer4(gl_FragCoord.xy);

  vec2 warp = vec2(noise(p / 90.0 + t * vec2(0.05, 0.02)),
                   noise(p / 90.0 + vec2(5.2, 1.3) - t * vec2(0.03, 0.04))) - 0.5;
  vec2 m = p + warp * 14.0;

  float ring = 0.0;
  float bend = 0.0;
  for (int i = 0; i < ${RIPPLE_COUNT}; i++) {
    vec3 r = ripples[i];
    float age = t - r.z;
    if (age < 0.0 || age > RIPPLE_LIFE) continue;
    float fade = 1.0 - age / RIPPLE_LIFE;
    float d = length(m - r.xy) - age * RIPPLE_SPEED;
    float wave = exp(-d * d / (RIPPLE_WIDTH * RIPPLE_WIDTH)) * fade;
    float trail = exp(-(d + 26.0) * (d + 26.0) / (RIPPLE_WIDTH * RIPPLE_WIDTH)) * fade * 0.5;
    ring = max(ring, max(wave, trail));
    bend += sin(clamp(d / 40.0, -PI, PI)) * fade * step(-80.0, d) * step(d, 80.0);
  }

  float depth = fbm(p / 520.0 + t * vec2(0.01, 0.004));
  float fogDiff = floor(smoothstep(0.35, 0.7, depth) * 2.0 + dither) / 2.0;
  vec3 color = mix(WATER_COLOR, FOG_COLOR, fogDiff * 0.7);

  vec2 ground = vec2(m.x, m.y * 2.2);
  float contour = fbm(ground / 420.0 + t * vec2(0.012, 0.004)) * 3.5 - t * 0.04 + bend * 0.35;
  float edge = abs(fract(contour) - 0.5);
  float line = step(edge, fwidth(contour) * 0.6);
  color = mix(color, LINE_COLOR, line * mix(0.45, 0.2, fogDiff));

  color = mix(color, SHALLOW_COLOR, step(0.3, ring + dither * 0.15));
  color = mix(color, FOAM_COLOR, step(0.7, ring + dither * 0.15));

  vec2 frame = (gl_FragCoord.xy - 0.5 * size) / size.y;
  color *= 1.0 - 0.22 * floor(smoothstep(0.45, 1.1, length(frame)) * 3.0 + dither) / 3.0;

  gl_FragColor = vec4(color, 1.0);
}
`

// CSS pixels per water pixel; the canvas is upscaled without smoothing.
const PIXEL_SIZE = 4
const MIN_TRAIL_GAP = 90
const MIN_TRAIL_MS = 180

export default class extends Controller {
  connect() {
    this.canvas = document.createElement("canvas")
    this.canvas.className = "water-ripples"
    this.canvas.setAttribute("aria-hidden", "true")
    this.gl = this.canvas.getContext("webgl", { antialias: false, alpha: false, powerPreference: "low-power" })
    if (!this.gl || !this.gl.getExtension("OES_standard_derivatives") || !this.#compile()) {
      this.gl = null
      return
    }

    this.element.prepend(this.canvas)
    this.element.classList.add("has-water")
    this.start = performance.now()
    this.visible = true
    this.ripples = new Float32Array(RIPPLE_COUNT * 3).fill(-1000)
    this.next = 0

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
    this.gl = null
    this.canvas.remove()
    this.element.classList.remove("has-water")
  }

  move(event) {
    if (this.last && (performance.now() - this.last.at < MIN_TRAIL_MS ||
        Math.hypot(event.clientX - this.last.x, event.clientY - this.last.y) < MIN_TRAIL_GAP)) return
    this.press(event)
  }

  press(event) {
    if (!this.gl || !this.#animating()) return
    const box = this.element.getBoundingClientRect()
    this.ripples.set([event.clientX - box.left, event.clientY - box.top, this.#time()], this.next * 3)
    this.next = (this.next + 1) % RIPPLE_COUNT
    this.last = { x: event.clientX, y: event.clientY, at: performance.now() }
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
    this.uniforms = Object.fromEntries(["time", "size", "scale", "ripples"]
      .map((name) => [name, gl.getUniformLocation(program, name)]))
    return true
  }

  #fit() {
    this.scale = 1 / PIXEL_SIZE
    this.canvas.width = Math.max(1, Math.round(this.element.clientWidth * this.scale))
    this.canvas.height = Math.max(1, Math.round(this.element.clientHeight * this.scale))
    this.gl.viewport(0, 0, this.canvas.width, this.canvas.height)
    this.#draw()
    this.#schedule()
  }

  #time() {
    return (performance.now() - this.start) / 1000
  }

  #animating() {
    return this.visible && !document.hidden && enabled(SETTINGS.transitions)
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
    const u = this.uniforms
    gl.uniform1f(u.time, this.#time())
    gl.uniform2f(u.size, this.canvas.width, this.canvas.height)
    gl.uniform1f(u.scale, this.scale)
    gl.uniform3fv(u.ripples, this.ripples)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }
}
