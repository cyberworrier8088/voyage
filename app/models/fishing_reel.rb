# frozen_string_literal: true

# A tick-for-tick replay of app/javascript/fishing_reel.js. The browser sends the ticks where the button
# went down or up, and the server plays the reel-in from the cast's seed to decide the catch. Every number
# is a Float and every random draw happens in the same order as the JavaScript, or the two drift apart.
class FishingReel
  TRACK = 568.0
  BAR_HEIGHT = 136.0
  TICK_MS = 1000.0 / 60
  FISH_ROOM = 548.0
  FISH_MAX = 532.0
  SIZE_MS = 800.0
  SPEED_DIFFICULTY_MAX = 50.0
  MOTIONS = { "mixed" => 0, "dart" => 1, "smooth" => 2, "sinker" => 3, "floater" => 4 }.freeze

  Result = Data.define(:outcome, :perfect, :shrinks, :ticks)

  def self.new_seed = SecureRandom.random_number(1...(2**32))

  def initialize(difficulty:, motion:, seed:, speed_difficulty_max: SPEED_DIFFICULTY_MAX)
    @d = difficulty.to_f
    @speed_d = [ speed_difficulty_max.to_f, @d ].min
    @motion = MOTIONS.fetch(motion, 0)
    @state = seed & 0xFFFFFFFF
    @bar_pos = TRACK - BAR_HEIGHT
    @bar_speed = 0.0
    @fish_pos = 508.0
    @fish_speed = 0.0
    @fish_target = (100 - @d) / 100 * FISH_ROOM
    @floater_sinker = 0.0
    @progress = 0.3
    @perfect = true
    @shrinks = 0
    @size_timer = SIZE_MS
  end

  # toggles: the 0-based play ticks, in increasing order, before which the button changed state.
  # The button starts released.
  def play(toggles, max_ticks:)
    holding = false
    index = 0
    max_ticks.times do |tick|
      while index < toggles.size && toggles[index] <= tick
        holding = !holding
        index += 1
      end
      outcome = step(holding)
      return Result.new(outcome:, perfect: @perfect, shrinks: @shrinks, ticks: tick + 1) if outcome
    end
    Result.new(outcome: :unfinished, perfect: @perfect, shrinks: @shrinks, ticks: max_ticks)
  end

  private

  def random
    @state = (@state ^ (@state << 13)) & 0xFFFFFFFF
    @state = (@state ^ (@state >> 17)) & 0xFFFFFFFF
    @state = (@state ^ (@state << 5)) & 0xFFFFFFFF
    @state / 4_294_967_296.0
  end

  def between(min, max) = min + (random * (max - min)).floor.to_f

  def step(holding)
    d = @d

    if random < d * (@motion == 2 ? 20 : 1) / 4000 && (@motion != 2 || @fish_target == -1)
      below = FISH_ROOM - @fish_pos
      above = @fish_pos
      percent = [ 99.0, d + between(10, 45) ].min / 100
      @fish_target = @fish_pos + between([ -above, below ].min.floor, below.floor) * percent
    end
    @floater_sinker = [ @floater_sinker - 0.01, -1.5 ].max if @motion == 4
    @floater_sinker = [ @floater_sinker + 0.01, 1.5 ].min if @motion == 3

    if (@fish_pos - @fish_target).abs > 3 && @fish_target != -1
      acceleration = (@fish_target - @fish_pos) / (between(10, 30) + (100 - @speed_d))
      @fish_speed += (acceleration - @fish_speed) / 5
    elsif @motion != 2 && random < d / 2000
      @fish_target = @fish_pos + (random < 0.5 ? between(-100, -51) : between(50, 101))
    else
      @fish_target = -1.0
    end
    if @motion == 1 && random < d / 1000
      @fish_target = @fish_pos + (random < 0.5 ? between(-100 - d * 2, -51) : between(50, 101 + d * 2))
    end
    @fish_target = [ -1.0, [ @fish_target, FISH_ROOM ].min ].max
    @fish_pos = [ FISH_MAX, [ 0.0, @fish_pos + @fish_speed + @floater_sinker ].max ].min

    in_bar = @fish_pos + 12 <= @bar_pos - 32 + BAR_HEIGHT && @fish_pos - 16 >= @bar_pos - 32
    in_bar = true if @fish_pos >= FISH_ROOM - BAR_HEIGHT && @bar_pos >= TRACK - BAR_HEIGHT - 4

    gravity = holding ? -0.25 : 0.25
    @bar_speed = 0.0 if holding && (@bar_pos == 0 || @bar_pos == TRACK - BAR_HEIGHT)
    gravity *= 0.6 if in_bar
    @bar_speed += gravity
    @bar_pos += @bar_speed
    if @bar_pos + BAR_HEIGHT > TRACK
      @bar_pos = TRACK - BAR_HEIGHT
      @bar_speed = -@bar_speed * 2 / 3
    elsif @bar_pos < 0
      @bar_pos = 0.0
      @bar_speed = -@bar_speed * 2 / 3
    end

    if in_bar
      @progress += 0.002
    else
      @perfect = false
      @progress -= 0.003
      @size_timer -= TICK_MS
      if @size_timer <= 0
        @shrinks += 1
        @size_timer = SIZE_MS
      end
    end
    @progress = [ 1.0, [ 0.0, @progress ].max ].min

    return :caught if @progress >= 1
    :escaped if @progress <= 0
  end
end
