// Harbor Lights engine. app/models/arcade/lights.rb replays the same rules on the server.
import { Rng } from "arcade/rng"

export const SIZES = {
  small: { rows: [4, 5, 6, 5, 4], taps: 7 },
  large: { rows: [5, 6, 7, 8, 7, 6, 5], taps: 11 }
}

export function neighbours(rows, row, col) {
  const cells = [[row, col], [row, col - 1], [row, col + 1]]
  for (const next of [row - 1, row + 1]) {
    if (next < 0 || next >= rows.length) continue
    const shift = rows[next] > rows[row] ? 0 : -1
    cells.push([next, col + shift], [next, col + shift + 1])
  }
  return cells.filter(([r, c]) => c >= 0 && c < rows[r])
}

export function allLit(lit) {
  return lit.every((row) => row.every(Boolean))
}

function flip(rows, lit, row, col) {
  const next = lit.map((line) => [...line])
  for (const [r, c] of neighbours(rows, row, col)) next[r][c] = !next[r][c]
  return next
}

function validMove(rows, move) {
  return Array.isArray(move) && move.length === 2 && Number.isInteger(move[0]) && Number.isInteger(move[1]) &&
    move[0] >= 0 && move[0] < rows.length && move[1] >= 0 && move[1] < rows[move[0]]
}

// Some tap sets cancel out, so taps keep coming until the board has a dark lantern.
export function start(seed, { variant = "small" } = {}) {
  const { rows, taps } = SIZES[variant]
  const rng = new Rng(seed)
  let lit = rows.map((n) => Array(n).fill(true))
  const odd = new Set()
  for (let i = 0; i < taps || allLit(lit); i++) {
    const row = rng.below(rows.length)
    const col = rng.below(rows[row])
    lit = flip(rows, lit, row, col)
    const key = `${row},${col}`
    odd.has(key) ? odd.delete(key) : odd.add(key)
  }
  return { variant, lit, par: odd.size, moves: [] }
}

export function apply(state, move) {
  const { rows } = SIZES[state.variant]
  if (allLit(state.lit) || !validMove(rows, move)) return state
  return { ...state, lit: flip(rows, state.lit, move[0], move[1]), moves: [...state.moves, [move[0], move[1]]] }
}
