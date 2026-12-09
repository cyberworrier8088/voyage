# frozen_string_literal: true

# Moves from this process's sockets go to the room as one message per tick, holding each cursor's
# latest position, so a browser receives one message a tick however many people are moving.
module MapParty
  module Moves
    TICK = 0.1

    @pending = {}
    @lock = Mutex.new
    @interval = TICK

    class << self
      # nil sends each move at once; channel tests use it to see broadcasts as they happen.
      attr_accessor :interval

      def add(move)
        @lock.synchronize { @pending[move[:id]] = move }
        interval ? start : flush
      end

      def discard(id) = @lock.synchronize { @pending.delete(id) }

      def flush
        moves = @lock.synchronize { @pending.values.tap { @pending = {} } }
        ActionCable.server.broadcast(MapCursorsChannel::STREAM, { type: "moves", cursors: moves }) if moves.any?
      end

      def reset!
        @lock.synchronize do
          @timer&.shutdown
          @timer = nil
          @pending = {}
        end
        @interval = TICK
      end

      private

      def start
        return if @timer&.running?

        @lock.synchronize do
          next if @timer&.running?

          @timer = Concurrent::TimerTask.new(execution_interval: interval) { flush }
          @timer.execute
        end
      end
    end
  end
end
