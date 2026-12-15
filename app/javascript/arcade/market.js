// Market Swap. app/models/arcade/market.rb replays runs on the server and must deal, refill and score
// the same way, taking draws in the same order.
import { Draws } from "arcade/draws"

export const SIZE = 7
export const CELLS = SIZE * SIZE
export const KINDS = 5
export const MOVES_PER_STALL = 18
const POINTS = 10
const FIRST_TARGET = 1200
const TARGET_STEP = 300

export const target = (stall) => FIRST_TARGET + TARGET_STEP * stall

// The draws are the run's draws so far. Those the opening board doesn't use stay queued for the swaps.
export function start(draws) {
  const queue = draws.slice()
  const board = deal(new Draws(queue))
  return { board, draws: queue, score: 0, stall: 0, stallScore: 0, stallMoves: 0, movesLeft: MOVES_PER_STALL,
           over: false, moves: [], steps: [], cleared: null, shuffled: false }
}

export function replay({ draws, moves }) {
  return moves.reduce((state, move) => apply(state, move) ?? state, start(draws))
}

// Queues the draws the server made for the next swap.
export function supply(state, draws) {
  return { ...state, draws: [...state.draws, ...draws] }
}

// Whether the swap makes a match. Refused swaps aren't sent to the server.
export function accepts(state, [from, to]) {
  if (state.over || !neighbours(from, to)) return false
  const board = state.board.slice()
  exchange(board, from, to)
  return matches(board).length > 0
}

export function neighbours(from, to) {
  if (!Number.isInteger(from) || !Number.isInteger(to) || from < 0 || to < 0 || from >= CELLS || to >= CELLS) return false
  const gap = Math.abs(from - to)
  return gap === SIZE || (gap === 1 && Math.floor(from / SIZE) === Math.floor(to / SIZE))
}

// Returns null when the swap is refused, so the tiles go back and no move is spent.
export function apply(state, [from, to]) {
  if (!accepts(state, [from, to])) return null
  const board = state.board.slice()
  exchange(board, from, to)

  const queue = state.draws.slice()
  const draws = new Draws(queue)
  const steps = []
  let { score, stall, stallScore, stallMoves, movesLeft } = state
  for (let chain = 1, cleared; (cleared = matches(board)).length; chain++) {
    const gained = POINTS * cleared.length * chain
    score += gained
    stallScore += gained
    cleared.forEach((cell) => { board[cell] = null })
    const fall = collapse(board, draws)
    steps.push({ cleared, gained, chain, board: board.slice(), fall })
  }

  stallMoves++
  movesLeft--
  let done = null
  if (stallScore >= target(stall)) {
    done = { score: stallScore, moves: stallMoves }
    stall++
    stallScore = stallMoves = 0
    movesLeft = MOVES_PER_STALL
  }
  const over = movesLeft === 0
  let next = board
  const shuffled = !over && !movable(board)
  if (shuffled) next = deal(draws)

  return { board: next, draws: queue, score, stall, stallScore, stallMoves, movesLeft, over,
           moves: [...state.moves, [from, to]], steps, cleared: done, shuffled }
}

function exchange(board, from, to) {
  [board[from], board[to]] = [board[to], board[from]]
}

function deal(draws) {
  for (;;) {
    const board = []
    for (let cell = 0; cell < CELLS; cell++) {
      const row = Math.floor(cell / SIZE), col = cell % SIZE
      let kind
      do {
        kind = draws.below(KINDS)
      } while ((col >= 2 && board[cell - 1] === kind && board[cell - 2] === kind) ||
               (row >= 2 && board[cell - SIZE] === kind && board[cell - 2 * SIZE] === kind))
      board.push(kind)
    }
    if (movable(board)) return board
  }
}

export function matches(board) {
  const found = new Set()
  for (let line = 0; line < SIZE; line++) {
    const row = [], col = []
    for (let i = 0; i < SIZE; i++) {
      row.push(line * SIZE + i)
      col.push(i * SIZE + line)
    }
    runs(board, row).forEach((cell) => found.add(cell))
    runs(board, col).forEach((cell) => found.add(cell))
  }
  return [...found]
}

function runs(board, cells) {
  const found = []
  let start = 0
  for (let i = 1; i <= SIZE; i++) {
    if (i < SIZE && board[cells[i]] !== null && board[cells[i]] === board[cells[start]]) continue
    if (i - start >= 3 && board[cells[start]] !== null) found.push(...cells.slice(start, i))
    start = i
  }
  return found
}

export function movable(board) {
  for (let cell = 0; cell < CELLS; cell++) {
    for (const other of [cell + 1, cell + SIZE]) {
      if (!neighbours(cell, other)) continue
      exchange(board, cell, other)
      const found = matches(board).length > 0
      exchange(board, cell, other)
      if (found) return true
    }
  }
  return false
}

// Tiles fall to the bottom of each column, then the gaps above are filled top to bottom, column by column.
// Returns how many rows each cell's tile fell, for the animation.
function collapse(board, draws) {
  const fall = new Array(CELLS).fill(0)
  for (let col = 0; col < SIZE; col++) {
    const kept = []
    for (let row = 0; row < SIZE; row++) {
      const kind = board[row * SIZE + col]
      if (kind !== null) kept.push([kind, row])
    }
    const empty = SIZE - kept.length
    for (let row = 0; row < SIZE; row++) {
      const cell = row * SIZE + col
      if (row < empty) {
        board[cell] = draws.below(KINDS)
        fall[cell] = empty
      } else {
        const [kind, from] = kept[row - empty]
        board[cell] = kind
        fall[cell] = row - from
      }
    }
  }
  return fall
}
