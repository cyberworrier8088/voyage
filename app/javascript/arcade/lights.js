// Harbor Lights engine. app/models/arcade/lights.rb replays the same rules on the server.
export const SIZES = {
  small: { rows: [4, 5, 6, 5, 4] },
  large: { rows: [5, 6, 7, 8, 7, 6, 5] }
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

export function allDark(lit) {
  return lit.every((row) => !row.some(Boolean))
}

export function finished(lit) {
  return allLit(lit) || allDark(lit)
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

// The server scrambles the board (app/models/arcade/lights.rb) and sends it without the taps it used.
export function start({ lit, par, dark_par: darkPar }, variant) {
  return { variant, lit, par, darkPar, moves: [] }
}

export function apply(state, move) {
  const { rows } = SIZES[state.variant]
  if (finished(state.lit) || !validMove(rows, move)) return state
  return { ...state, lit: flip(rows, state.lit, move[0], move[1]), moves: [...state.moves, [move[0], move[1]]] }
}
