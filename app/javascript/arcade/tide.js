import { Draws } from "arcade/draws"

// Lengths are in bubble radii. A move is the shot's angle in tenths of a degree, counterclockwise from the
// right-hand wall, so a replay never depends on how the angle was aimed. app/models/arcade/tide.rb replays
// runs, so draws must be taken, and the trace's floating-point steps made, in the same order in both.
export const KINDS = ["quicksand-island", "mount-blair", "merino-fields", "pyrospokes", "ferris-city"]
export const COLUMNS = 9
export const LINE_ROW = 12
export const START_ROWS = 5
export const SHOTS_PER_DROP = 6
export const MIN_ANGLE = 100
export const MAX_ANGLE = 1700
export const POP_SCORE = 10
export const FALL_SCORE = 20

const ROW_HEIGHT = Math.sqrt(3)
const STEP = 0.05
const CONTACT = 1.8
export const WIDTH = COLUMNS * 2
export const LINE_Y = 2 + (LINE_ROW - 1) * ROW_HEIGHT
export const SHOOTER = { x: WIDTH / 2, y: LINE_Y + 3 }
export const HEIGHT = SHOOTER.y + 1.75

export function rowLength(row) {
  return row % 2 ? COLUMNS - 1 : COLUMNS
}

export function cellCenter(state, row, column) {
  return { x: 1 + column * 2 + (row % 2), y: (row + state.drops) * ROW_HEIGHT + 1 }
}

export function ceilingY(state) {
  return state.drops * ROW_HEIGHT
}

// The draws are the run's draws so far. Those the opening doesn't use stay queued for the shots.
export function start(draws) {
  const queue = draws.slice()
  const source = new Draws(queue)
  const grid = Array.from({ length: LINE_ROW + 1 }, (_, row) =>
    Array.from({ length: rowLength(row) }, () => (row < START_ROWS ? source.below(KINDS.length) : null)))
  const state = { draws: queue, grid, drops: 0, shots: 0, score: 0, removed: 0, moves: [], current: null, next: null, over: null }
  state.current = deal(state)
  state.next = deal(state)
  return state
}

export function replay({ draws, moves }) {
  return moves.reduce(apply, start(draws))
}

// Queues the draws the server made for the next shot.
export function supply(state, draws) {
  return { ...state, draws: [...state.draws, ...draws] }
}

export function clampAngle(angle) {
  return Math.min(MAX_ANGLE, Math.max(MIN_ANGLE, Math.round(angle)))
}

export function apply(state, move) {
  return shoot(state, move).state
}

// Returns the next state and what the shot did, so a view can animate it.
export function shoot(previous, move) {
  if (previous.over) return { state: previous, path: [], placed: null, popped: [], fallen: [] }
  const state = structuredClone(previous)
  const angle = clampAngle(move)
  const { path, cell } = trace(state, angle)
  const kind = state.current
  state.grid[cell.row][cell.column] = kind
  state.moves.push(angle)
  state.shots += 1

  const group = connected(state, cell, (other) => other === kind)
  const popped = group.length >= 3 ? group : []
  for (const { row, column } of popped) state.grid[row][column] = null
  const fallen = popped.length ? unattached(state) : []
  for (const { row, column } of fallen) state.grid[row][column] = null

  const withKinds = (cells) => cells.map((at) => ({ ...at, kind: at.row === cell.row && at.column === cell.column ? kind : at.kind }))
  state.score += popped.length * POP_SCORE + fallen.length * FALL_SCORE
  state.removed += popped.length + fallen.length

  if (kindsOnBoard(state).length === 0) {
    state.over = "won"
    state.current = state.next = null
  } else {
    if (state.shots % SHOTS_PER_DROP === 0) state.drops += 1
    if (filled(state).some(({ row }) => row + state.drops >= LINE_ROW)) state.over = "lost"
    const kinds = kindsOnBoard(state)
    state.current = kinds.includes(state.next) ? state.next : deal(state)
    state.next = deal(state)
  }
  return { state, path, placed: { ...cell, kind }, popped: withKinds(popped), fallen: withKinds(fallen) }
}

// Follows the shot from the shooter, off the side walls, until it touches a bubble or the ceiling.
export function trace(state, angle) {
  const radians = (angle / 10) * (Math.PI / 180)
  let dx = Math.cos(radians) * STEP
  const dy = -Math.sin(radians) * STEP
  let { x, y } = SHOOTER
  const path = [{ x, y }]
  const bubbles = filled(state).map((cell) => cellCenter(state, cell.row, cell.column))
  const top = ceilingY(state) + 1
  for (let step = 0; step < 20000; step++) {
    x += dx
    y += dy
    if (x < 1 || x > WIDTH - 1) {
      x = x < 1 ? 2 - x : 2 * (WIDTH - 1) - x
      dx = -dx
      path.push({ x: x < WIDTH / 2 ? 1 : WIDTH - 1, y })
    }
    if (y <= top || bubbles.some((b) => (b.x - x) ** 2 + (b.y - y) ** 2 < CONTACT * CONTACT)) break
  }
  path.push({ x, y })
  return { path, cell: nearestEmpty(state, x, y) }
}

export function kindsOnBoard(state) {
  return [...new Set(filled(state).map(({ kind }) => kind))].sort((a, b) => a - b)
}

export function filled(state) {
  const cells = []
  state.grid.forEach((kinds, row) => kinds.forEach((kind, column) => { if (kind !== null) cells.push({ row, column, kind }) }))
  return cells
}

function deal(state) {
  const kinds = kindsOnBoard(state)
  if (!kinds.length) return null
  return kinds[new Draws(state.draws).below(kinds.length)]
}

function nearestEmpty(state, x, y) {
  let best = null
  state.grid.forEach((cells, row) => {
    if (row + state.drops > LINE_ROW) return
    cells.forEach((kind, column) => {
      if (kind !== null) return
      const center = cellCenter(state, row, column)
      const distance = (center.x - x) ** 2 + (center.y - y) ** 2
      if (!best || distance < best.distance) best = { row, column, distance }
    })
  })
  return { row: best.row, column: best.column }
}

export function neighbours(row, column) {
  const shift = row % 2
  return [
    [row, column - 1], [row, column + 1],
    [row - 1, column - 1 + shift], [row - 1, column + shift],
    [row + 1, column - 1 + shift], [row + 1, column + shift]
  ].filter(([r, c]) => r >= 0 && r <= LINE_ROW && c >= 0 && c < rowLength(r))
}

function connected(state, from, matches) {
  const seen = new Set([`${from.row},${from.column}`])
  const queue = [from]
  const found = []
  while (queue.length) {
    const cell = queue.shift()
    found.push(cell)
    for (const [row, column] of neighbours(cell.row, cell.column)) {
      const key = `${row},${column}`
      const kind = state.grid[row][column]
      if (seen.has(key) || kind === null || !matches(kind)) continue
      seen.add(key)
      queue.push({ row, column, kind })
    }
  }
  return found
}

function unattached(state) {
  const attached = new Set()
  state.grid[0].forEach((kind, column) => {
    if (kind === null || attached.has(`0,${column}`)) return
    connected(state, { row: 0, column }, () => true).forEach(({ row, column: c }) => attached.add(`${row},${c}`))
  })
  return filled(state).filter(({ row, column }) => !attached.has(`${row},${column}`))
}
