// A run's random numbers, made by the server (app/models/arcade/draws.rb) and sent once the run has used
// them. Takes from the front of `values`, so give it an array the state already owns.
export class Draws {
  constructor(values) {
    this.values = values
  }

  below(limit) {
    if (!this.values.length) throw new RangeError("no draw left")
    const value = this.values.shift()
    if (!Number.isInteger(value) || value < 0 || value >= limit) throw new RangeError(`draw ${value} is not below ${limit}`)
    return value
  }
}
