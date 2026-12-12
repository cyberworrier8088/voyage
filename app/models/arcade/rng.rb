# frozen_string_literal: true

module Arcade
  # Park-Miller minimal standard generator. app/javascript/arcade/rng.js must return the same sequence.
  class Rng
    MODULUS = 2_147_483_647
    MULTIPLIER = 16_807

    def self.new_seed = rand(1...MODULUS)

    def initialize(seed)
      raise ArgumentError, "seed must be 1 to #{MODULUS - 1}" unless seed.is_a?(Integer) && seed.between?(1, MODULUS - 1)

      @state = seed
    end

    def next_int = @state = @state * MULTIPLIER % MODULUS

    def float = (next_int - 1) / (MODULUS - 1).to_f

    def below(limit) = (float * limit).floor
  end
end
