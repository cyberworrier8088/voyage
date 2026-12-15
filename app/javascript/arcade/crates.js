import { Draws } from "arcade/draws"

// app/models/arcade/crates.rb replays runs and must deal, drop and clear the same way, taking draws in the
// same order.
export const WIDTH = 8
export const HEIGHT = 16
export const TICK_MS = 10
export const ROWS_PER_SPEED = 8

// Each shape sits in a square box and turns clockwise inside it.
export const PIECES = [
  { box: 3, cells: [[0, 1], [1, 1], [2, 1]] },
  { box: 2, cells: [[0, 0], [0, 1], [1, 1]] },
  { box: 4, cells: [[0, 1], [1, 1], [2, 1], [3, 1]] },
  { box: 2, cells: [[0, 0], [1, 0], [0, 1], [1, 1]] },
  { box: 3, cells: [[1, 0], [0, 1], [1, 1], [2, 1]] },
  { box: 3, cells: [[1, 0], [2, 0], [0, 1], [1, 1]] },
  { box: 3, cells: [[0, 0], [1, 0], [1, 1], [2, 1]] },
  { box: 3, cells: [[0, 0], [0, 1], [1, 1], [2, 1]] },
  { box: 3, cells: [[2, 0], [0, 1], [1, 1], [2, 1]] }
]

const TURNS = PIECES.map(({ box, cells }) => {
  const turns = [cells]
  for (let i = 1; i < 4; i++) turns.push(turns[i - 1].map(([x, y]) => [box - 1 - y, x]))
  return turns
})

export function shape(kind, turn = 0) {
  return TURNS[kind][turn % 4]
}

export function speed(rows) {
  return Math.floor(rows / ROWS_PER_SPEED) + 1
}

export function interval(rows) {
  return Math.max(5, Math.round(80 * 0.8 ** (speed(rows) - 1)))
}

// The server sends a piece's draw only after the lock that deals it, so `next` is null until it arrives.
// A lock that needs a piece nobody has dealt yet leaves the game `waiting`, with its clock stopped.
export function start(draws) {
  const state = { draws: draws.slice(), cells: Array(WIDTH * HEIGHT).fill(0), recent: [], piece: null, next: null,
                  rows: 0, placed: 0, tick: 0, due: 0, over: false, waiting: false, cleared: [] }
  state.next = deal(state)
  spawn(state)
  return state
}

export function replay({ draws, moves, tick }) {
  const played = moves.reduce(apply, start(draws))
  return tick === null ? played : advance(played, tick)
}

export function supply(previous, draws) {
  const state = copy(previous)
  state.draws.push(...draws)
  if (state.next === null && !state.over) state.next = deal(state)
  if (state.waiting && state.next !== null) {
    state.waiting = false
    spawn(state)
  }
  return state
}

export function advance(previous, tick) {
  if (previous.over || previous.waiting || tick <= previous.tick) return previous
  const state = copy(previous)
  while (!state.over && !state.waiting && state.due <= tick) {
    state.tick = state.due
    if (!shift(state, 0, 1)) lock(state)
    else state.due = state.tick + interval(state.rows)
  }
  if (!state.waiting) state.tick = Math.max(state.tick, tick)
  return state
}

export function apply(previous, [tick, key]) {
  const state = copy(advance(previous, tick))
  if (state.over || state.waiting) return state
  state.cleared = []
  if (key === "left") shift(state, -1, 0)
  else if (key === "right") shift(state, 1, 0)
  else if (key === "turn") turn(state)
  else if (key === "down") {
    if (shift(state, 0, 1)) state.due = state.tick + interval(state.rows)
    else lock(state)
  } else if (key === "drop") {
    while (shift(state, 0, 1));
    lock(state)
  }
  return state
}

export function landing(state) {
  const { piece } = state
  if (!piece) return null
  let y = piece.y
  while (fits(state.cells, piece.kind, piece.turn, piece.x, y + 1)) y++
  return { ...piece, y }
}

export function cellsOf({ kind, turn, x, y }) {
  return shape(kind, turn).map(([cx, cy]) => [x + cx, y + cy])
}

function copy(state) {
  return { ...state, draws: state.draws.slice(), cells: state.cells.slice(), recent: state.recent.slice(),
           piece: state.piece && { ...state.piece } }
}

function fits(cells, kind, turn, x, y) {
  return shape(kind, turn).every(([cx, cy]) => {
    const col = x + cx, row = y + cy
    return col >= 0 && col < WIDTH && row >= 0 && row < HEIGHT && cells[row * WIDTH + col] === 0
  })
}

function shift(state, dx, dy) {
  const { piece } = state
  if (!fits(state.cells, piece.kind, piece.turn, piece.x + dx, piece.y + dy)) return false
  piece.x += dx
  piece.y += dy
  return true
}

function turn(state) {
  const { piece } = state
  const next = (piece.turn + 1) % 4
  for (const dx of [0, -1, 1]) {
    if (fits(state.cells, piece.kind, next, piece.x + dx, piece.y)) {
      piece.turn = next
      piece.x += dx
      return true
    }
  }
  return false
}

function lock(state) {
  for (const [col, row] of cellsOf(state.piece)) state.cells[row * WIDTH + col] = state.piece.kind + 1
  const full = []
  for (let row = 0; row < HEIGHT; row++) {
    if (state.cells.slice(row * WIDTH, (row + 1) * WIDTH).every(Boolean)) full.push(row)
  }
  if (full.length) {
    const kept = state.cells.filter((_, i) => !full.includes(Math.floor(i / WIDTH)))
    state.cells = Array(full.length * WIDTH).fill(0).concat(kept)
    state.rows += full.length
  }
  state.cleared = full
  state.placed++
  spawn(state)
}

function spawn(state) {
  if (state.next === null) {
    state.piece = null
    state.waiting = true
    return
  }
  const kind = state.next
  const { box, cells } = PIECES[kind]
  state.next = deal(state)
  state.piece = { kind, turn: 0, x: Math.floor((WIDTH - box) / 2), y: -Math.min(...cells.map(([, y]) => y)) }
  state.due = state.tick + interval(state.rows)
  if (!fits(state.cells, kind, 0, state.piece.x, state.piece.y)) state.over = true
}

// The same piece is never dealt three times in a row.
function deal(state) {
  if (!state.draws.length) return null
  const draws = new Draws(state.draws)
  const [a, b] = state.recent
  let kind
  if (state.recent.length === 2 && a === b) {
    kind = draws.below(PIECES.length - 1)
    if (kind >= a) kind++
  } else {
    kind = draws.below(PIECES.length)
  }
  state.recent = [...state.recent, kind].slice(-2)
  return kind
}
