import { Controller } from "@hotwired/stimulus"
import { SETTINGS, SETTINGS_CHANGED, enabled } from "settings"

const RIPPLE_COUNT = 8
const FISH_COUNT = 7

const VERTEX = `
attribute vec2 position;
void main() { gl_Position = vec4(position, 0.0, 1.0); }
`

// Same contour lines as water_controller.js with the site's blue/sky tokens, without a shore map; clicks add expanding
// rings and hovering bends the water around the pointer. Positions are in CSS pixels.
const FRAGMENT = `
#extension GL_OES_standard_derivatives : enable
precision highp float;
uniform float time;
uniform vec2 size;
uniform float scale;
uniform vec3 ripples[${RIPPLE_COUNT}];
uniform vec3 pointer;
uniform vec4 fishes[${FISH_COUNT}];

const float PI = 3.14159265;
const vec3 SHALLOW_COLOR = vec3(0.50, 0.82, 0.83);
const vec3 WATER_COLOR = vec3(0.24, 0.55, 0.70);
const vec3 FOG_COLOR = vec3(0.09, 0.40, 0.56);
const vec3 LINE_COLOR = vec3(0.64, 0.87, 0.88);
const vec3 FOAM_COLOR = vec3(0.96, 0.96, 0.92);
const float RIPPLE_LIFE = 2.6;
const float RIPPLE_SPEED = 90.0;
const float RIPPLE_WIDTH = 10.0;
const float HOVER_RADIUS = 140.0;
const vec3 INK_COLOR = vec3(0.14, 0.07, 0.22);
const vec3 WOOD_COLOR = vec3(0.55, 0.35, 0.25);
const vec3 WOOD_DARK_COLOR = vec3(0.38, 0.23, 0.19);
const vec3 BOBBER_COLOR = vec3(0.86, 0.33, 0.29);
const float BOAT_SCALE = 2.0;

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

float segment(vec2 p, vec2 a, vec2 b) {
  vec2 pa = p - a;
  vec2 ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// state is (x, y, heading, tail phase), simulated in JS.
float fish(vec2 p, vec4 state, float i) {
  vec2 d = p - state.xy;
  vec2 f = vec2(cos(state.z), sin(state.z));
  vec2 q = vec2(dot(d, f), dot(d, vec2(-f.y, f.x))) / (1.1 + 0.6 * hash(vec2(i, 7.9)));
  q.y += sin(state.w) * max(0.0, -q.x - 4.0) * 0.18;

  float body = step(length(q / vec2(16.0, 5.5)), 1.0);
  float tail = step(-26.0, q.x) * step(q.x, -12.0) * step(abs(q.y), (-q.x - 12.0) * 0.6);
  return max(body, tail);
}

float hull(vec2 b, float g) {
  float x = clamp(b.x / 32.0, -0.9, 1.0);
  float width = b.x > 0.0 ? 12.0 * (1.0 - x * x) : 12.0 * sqrt(1.0 - x * x * x * x);
  return step(-29.0 - g, b.x) * step(b.x, 32.0 + g) * step(abs(b.y), width + g);
}

void main() {
  vec2 p = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y) / scale;
  vec2 view = size / scale;
  float t = time;
  float dither = bayer4(gl_FragCoord.xy);

  vec2 warp = vec2(noise(p / 90.0 + t * vec2(0.05, 0.02)),
                   noise(p / 90.0 + vec2(5.2, 1.3) - t * vec2(0.03, 0.04))) - 0.5;
  vec2 m = p + warp * 14.0;

  vec2 toPointer = m - pointer.xy;
  float pull = exp(-dot(toPointer, toPointer) / (HOVER_RADIUS * HOVER_RADIUS)) * pointer.z;
  m -= toPointer * pull * 0.2;

  float ring = 0.0;
  float bend = pull * sin(t * 2.0 - length(toPointer) / 30.0) * 0.5;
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

  float shadow = 0.0;
  for (int i = 0; i < ${FISH_COUNT}; i++) shadow = max(shadow, fish(m, fishes[i], float(i)));
  color = mix(color, FOG_COLOR * 0.8, shadow * 0.55);

  vec2 ground = vec2(m.x, m.y * 2.2);
  float contour = fbm(ground / 420.0 + t * vec2(0.012, 0.004)) * 3.5 - t * 0.04 + bend * 0.35;
  float edge = abs(fract(contour) - 0.5);
  float line = step(edge, fwidth(contour) * 0.6);
  color = mix(color, LINE_COLOR, line * mix(0.45, 0.2, fogDiff));

  color = mix(color, SHALLOW_COLOR, step(0.3, ring + dither * 0.15));
  color = mix(color, FOAM_COLOR, step(0.7, ring + dither * 0.15));

  vec2 boat = vec2(max(view.x * 0.17, 190.0), view.y - 60.0) + vec2(sin(t * 0.4), sin(t * 0.7)) * 2.0;
  float angle = -0.25 + sin(t * 0.5) * 0.05;
  mat2 toBoat = mat2(cos(angle), -sin(angle), sin(angle), cos(angle)) / BOAT_SCALE;
  mat2 fromBoat = mat2(cos(angle), sin(angle), -sin(angle), cos(angle)) * BOAT_SCALE;
  vec2 b = toBoat * (p - boat);
  vec2 tip = vec2(-46.0, 8.0);
  vec2 rodTip = boat + fromBoat * tip;

  float bite = smoothstep(8.0, 8.2, mod(t, 11.0)) * (1.0 - smoothstep(9.2, 9.6, mod(t, 11.0)));
  vec2 bobber = rodTip + vec2(-70.0 + sin(t * 0.9) * 2.0, -4.0 + sin(t * 1.3) * 2.0);
  vec2 fromBobber = p - bobber;
  float bobberSize = 7.0 - bite * 3.0;

  float age = fract(t / (2.4 - bite * 1.4));
  float bobberRing = step(abs(length(fromBobber) - (7.0 + age * 24.0)), 2.2);
  color = mix(color, LINE_COLOR, bobberRing * (1.0 - age) * step(dither, 0.9));

  color = mix(color, FOG_COLOR, hull(toBoat * (p - boat - vec2(5.0, 7.0)), 0.0) * 0.6);
  float lap = hull(b, 6.0) * (1.0 - hull(b, 3.0));
  color = mix(color, FOAM_COLOR, lap * step(0.72, noise(b * 0.35 + t * 1.5) + dither * 0.1));

  color = mix(color, INK_COLOR, step(segment(p, rodTip, bobber), 2.2) * 0.7);
  color = mix(color, INK_COLOR, step(length(fromBobber), bobberSize + 2.5));
  color = mix(color, BOBBER_COLOR, step(length(fromBobber), bobberSize));
  color = mix(color, FOAM_COLOR, step(length(fromBobber + vec2(1.5, 1.5)), 1.8));

  vec2 rodBase = vec2(-14.0, 4.0);
  color = mix(color, INK_COLOR, hull(b, 3.0));
  float bench = min(step(abs(b.x + 12.0), 3.0) + step(abs(b.x - 10.0), 3.0), 1.0);
  color = mix(color, mix(WOOD_COLOR, WOOD_DARK_COLOR, hull(b, -3.5) * (1.0 - bench)), hull(b, 0.0));
  color = mix(color, INK_COLOR, step(segment(b, rodBase, tip), 2.5));
  color = mix(color, WOOD_COLOR, step(segment(b, rodBase, tip), 1.0));

  vec2 frame = (gl_FragCoord.xy - 0.5 * size) / size.y;
  color *= 1.0 - 0.22 * floor(smoothstep(0.45, 1.1, length(frame)) * 3.0 + dither) / 3.0;

  gl_FragColor = vec4(color, 1.0);
}
`

// CSS pixels per water pixel; the canvas is upscaled without smoothing.
const PIXEL_SIZE = 4
const HOVER_EASE = 0.12
const FLEE_RADIUS = 130
const FLEE_SPEED = 110
const TURN_RATE = 1.5
const MAX_STEP = 0.05

const turnToward = (angle, target, limit) => {
  const delta = ((((target - angle) % (2 * Math.PI)) + 3 * Math.PI) % (2 * Math.PI)) - Math.PI
  return angle + Math.max(-limit, Math.min(limit, delta))
}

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
    this.pointer = new Float32Array(3)
    this.fishes = new Float32Array(FISH_COUNT * 4)
    this.school = Array.from({ length: FISH_COUNT }, (_, i) => {
      const direction = i % 2 ? -1 : 1
      const cruise = 12 + Math.random() * 14
      return {
        x: Math.random() * this.element.clientWidth,
        y: 0,
        lane: 0.08 + 0.84 * Math.random(),
        angle: direction > 0 ? 0 : Math.PI,
        direction,
        cruise,
        speed: cruise,
        phase: Math.random() * 6,
      }
    })
    for (const fish of this.school) fish.y = fish.lane * this.element.clientHeight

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
    if (!this.gl) return
    const box = this.element.getBoundingClientRect()
    this.hover = { x: event.clientX - box.left, y: event.clientY - box.top, strength: 1 }
    if (this.pointer[2] < 0.01) this.pointer.set([this.hover.x, this.hover.y], 0)
  }

  leave() {
    if (this.hover) this.hover.strength = 0
  }

  press(event) {
    if (!this.gl || !this.#animating()) return
    const box = this.element.getBoundingClientRect()
    this.ripples.set([event.clientX - box.left, event.clientY - box.top, this.#time()], this.next * 3)
    this.next = (this.next + 1) % RIPPLE_COUNT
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
    this.uniforms = Object.fromEntries(["time", "size", "scale", "ripples", "pointer", "fishes"]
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
    if (this.hover) {
      const target = [this.hover.x, this.hover.y, this.hover.strength]
      for (let i = 0; i < 3; i++) this.pointer[i] += (target[i] - this.pointer[i]) * HOVER_EASE
    }
    gl.uniform3fv(u.pointer, this.pointer)
    this.#swim()
    gl.uniform4fv(u.fishes, this.fishes)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }

  #swim() {
    const now = this.#time()
    const step = Math.min(MAX_STEP, now - (this.lastSwim ?? now))
    this.lastSwim = now
    const width = this.element.clientWidth
    const height = this.element.clientHeight

    this.school.forEach((fish, i) => {
      const dx = fish.x - (this.hover?.x ?? 0)
      const dy = fish.y - (this.hover?.y ?? 0)
      const fear = this.pointer[2] * Math.max(0, 1 - Math.hypot(dx, dy) / FLEE_RADIUS)

      let target
      if (fear > 0) {
        target = Math.atan2(dy, dx)
      } else {
        fish.direction = Math.cos(fish.angle) >= 0 ? 1 : -1
        const drift = Math.max(-0.5, Math.min(0.5, (fish.lane * height - fish.y) / 150)) + Math.sin(now * 0.35 + i * 2.1) * 0.3
        target = fish.direction > 0 ? drift : Math.PI - drift
      }

      fish.angle = turnToward(fish.angle, target, (TURN_RATE + fear * 8) * step)
      fish.speed += (fish.cruise + FLEE_SPEED * fear - fish.speed) * Math.min(1, step * (fear > 0 ? 8 : 1.5))
      fish.x += Math.cos(fish.angle) * fish.speed * step
      fish.y = Math.max(10, Math.min(height - 10, fish.y + Math.sin(fish.angle) * fish.speed * step))
      if (fish.x > width + 80) fish.x = -80
      if (fish.x < -80) fish.x = width + 80
      fish.phase += step * (5 + fish.speed * 0.2)

      this.fishes.set([fish.x, fish.y, fish.angle, fish.phase], i * 4)
    })
  }
}
