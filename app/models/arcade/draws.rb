# frozen_string_literal: true

module Arcade
  # The random numbers of one run. An engine asks for them with `below(limit)`: the run's recorded draws
  # come back first, in order, then new ones from `fresh`, which are recorded. A browser only ever gets
  # draws the run has already made, so it can't read ahead the way it could from a seed.
  class Draws
    module Secure
      def self.below(limit) = SecureRandom.random_number(limit)
    end

    attr_reader :values

    def initialize(values = [])
      @values = values.dup
      @fresh = Arcade.fresh_draws(@values.size)
      @cursor = 0
    end

    def below(limit)
      if @cursor < @values.size
        value = @values[@cursor]
        raise ArgumentError, "recorded draw #{value} is not below #{limit}" unless value.between?(0, limit - 1)
      else
        value = @fresh.below(limit)
        @values << value
      end
      @cursor += 1
      value
    end
  end
end
