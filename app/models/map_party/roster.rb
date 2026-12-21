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
      # A member's tabs share one cursor, so each entry records the subscription that last moved it.
      # True when the cursor wasn't on the list, meaning browsers have to be told who it is.
      def put(tag, cursor, owner:) = backend.write(tag, cursor.merge(seen: Time.current.to_f, owner: owner).to_json)

      # Only the subscription that last moved the cursor can take it off, so a tab closing
      # doesn't hide the cursor another tab is still moving. True when it was removed.
      def remove(tag, owner:) = backend.delete_if_owner(tag, owner)

      # True once per window per name, across every process, so a limit can't be dodged by
      # opening more subscriptions or landing on the other web replica.
      def claim(name, seconds) = backend.claim(name, seconds)

      # Most recent first, capped, and pruned of cursors whose socket died without unsubscribing.
      def all(except: nil)
        cutoff = (Time.current - FRESH).to_f
        stale, fresh = backend.read_all.map { |tag, json| [ tag, JSON.parse(json) ] }
                              .partition { |_, cursor| cursor["seen"] < cutoff }
        stale.each { |tag, _| backend.delete_if_stale(tag, cutoff) }
        fresh.reject { |tag, _| tag == except }.map { |_, cursor| cursor.except("owner") }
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

      DELETE_IF_OWNER = <<~LUA
        local json = redis.call("HGET", KEYS[1], ARGV[1])
        if json and cjson.decode(json).owner == ARGV[2] then return redis.call("HDEL", KEYS[1], ARGV[1]) end
        return 0
      LUA

      DELETE_IF_STALE = <<~LUA
        local json = redis.call("HGET", KEYS[1], ARGV[1])
        if json and cjson.decode(json).seen < tonumber(ARGV[2]) then return redis.call("HDEL", KEYS[1], ARGV[1]) end
        return 0
      LUA

      def write(tag, json)
        added, _ = @redis.pipelined do |pipe|
          pipe.hset(@key, tag, json)
          pipe.expire(@key, EXPIRES_IN)
        end
        added == 1
      end

      # A cursor may have moved since read_all. Check and delete in the same operation.
      def delete_if_stale(tag, cutoff) = @redis.eval(DELETE_IF_STALE, keys: [ @key ], argv: [ tag, cutoff ]) == 1

      def delete_if_owner(tag, owner) = @redis.eval(DELETE_IF_OWNER, keys: [ @key ], argv: [ tag, owner ]) == 1

      def claim(name, seconds) = @redis.set("#{@key}:claim:#{name}", 1, nx: true, px: (seconds * 1000).ceil)

      def read_all = @redis.hgetall(@key)

      def clear = @redis.del(@key)
    end

    class MemoryBackend
      def initialize
        @entries = {}
        @claims = {}
        @lock = Mutex.new
      end

      def write(tag, json)
        @lock.synchronize do
          added = !@entries.key?(tag)
          @entries[tag] = json
          added
        end
      end

      def delete_if_stale(tag, cutoff)
        @lock.synchronize do
          next false unless @entries[tag] && JSON.parse(@entries[tag])["seen"] < cutoff

          @entries.delete(tag)
          true
        end
      end

      def delete_if_owner(tag, owner)
        @lock.synchronize do
          next false unless @entries[tag] && JSON.parse(@entries[tag])["owner"] == owner

          @entries.delete(tag)
          true
        end
      end

      def read_all = @lock.synchronize { @entries.dup }

      def claim(name, seconds)
        @lock.synchronize do
          now = Time.current.to_f
          next false if @claims[name].to_f > now

          @claims.delete_if { |_, until_at| until_at <= now }
          @claims[name] = now + seconds
          true
        end
      end

      def clear = @lock.synchronize { @entries.clear; @claims.clear }
    end
  end
end
