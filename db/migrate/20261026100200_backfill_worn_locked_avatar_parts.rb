# frozen_string_literal: true

# Parts that become prize-only stay on anyone already wearing them.
class BackfillWornLockedAvatarParts < ActiveRecord::Migration[8.1]
  LOCKED = { "headwear" => %w[9 17 23 26], "neckwear" => %w[4 10] }.freeze

  def up
    LOCKED.each do |layer, names|
      names.each do |name|
        execute <<~SQL.squish
          INSERT INTO unlocks (user_id, kind, key, created_at)
          SELECT id, 0, '#{layer}/#{name}', NOW() FROM users
          WHERE avatar_parts->>'#{layer}' = '#{name}'
          ON CONFLICT DO NOTHING
        SQL
      end
    end
  end

  def down; end
end
