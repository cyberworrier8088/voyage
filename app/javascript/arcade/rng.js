// Park-Miller minimal standard generator. app/models/arcade/rng.rb must return the same sequence.
const MODULUS = 2147483647
const MULTIPLIER = 16807

export class Rng {
  constructor(seed) {
    if (!Number.isInteger(seed) || seed < 1 || seed > MODULUS - 1) throw new RangeError(`seed must be 1 to ${MODULUS - 1}`)
    this.state = seed
  }

  nextInt() {
    this.state = (this.state * MULTIPLIER) % MODULUS
    return this.state
  }

  float() {
    return (this.nextInt() - 1) / (MODULUS - 1)
  }

  below(limit) {
    return Math.floor(this.float() * limit)
  }
}
