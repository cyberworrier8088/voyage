# frozen_string_literal: true

# The cursors on the map right now, so a newcomer gets everyone in one message instead of the
# whole room re-sending to them. Kept where the cable adapter is: Redis in production, this
# process's memory with the single-process async and test adapters.
module MapParty
  module Roster
    FRESH = 30.seconds
    LIMIT = 100
    KEY = "map_party:roster"

    class << self
      def put(tag, cursor) = backend.write(tag, cursor.merge(seen: Time.current.to_f).to_json)

      def remove(tag) = backend.delete(tag)

      # Most recent first, capped, and pruned of cursors whose socket died without unsubscribing.
      def all(except: nil)
        cutoff = (Time.current - FRESH).to_f
        stale, fresh = backend.read_all.map { |tag, json| [ tag, JSON.parse(json) ] }
                              .partition { |_, cursor| cursor["seen"] < cutoff }
        stale.each { |tag, _| backend.delete(tag) }
        fresh.reject { |tag, _| tag == except }.map(&:last)
             .sort_by { |cursor| -cursor["seen"] }.first(LIMIT)
      end

      def clear = backend.clear

      def backend
        @backend ||= begin
          cable = ActionCable.server.config.cable || {}
          if cable["adapter"].to_s == "redis"
            RedisBackend.new(cable["url"], [ cable["channel_prefix"], KEY ].compact.join(":"))
          else
            MemoryBackend.new
          end
        end
      end
    end

    class RedisBackend
      # Every write pushes the expiry out, so the hash disappears an hour after the map empties.
      EXPIRES_IN = 1.hour.to_i

      def initialize(url, key)
        @redis = Redis.new(url: url)
        @key = key
      end

      def write(tag, json)
        @redis.pipelined do |pipe|
          pipe.hset(@key, tag, json)
          pipe.expire(@key, EXPIRES_IN)
        end
      end

      def delete(tag) = @redis.hdel(@key, tag)

      def read_all = @redis.hgetall(@key)

      def clear = @redis.del(@key)
    end

    class MemoryBackend
      def initialize
        @entries = {}
        @lock = Mutex.new
      end

      def write(tag, json) = @lock.synchronize { @entries[tag] = json }

      def delete(tag) = @lock.synchronize { @entries.delete(tag) }

      def read_all = @lock.synchronize { @entries.dup }

      def clear = @lock.synchronize { @entries.clear }
    end
  end
end
