# frozen_string_literal: true

# Prestige levels now need n**4 million lifetime tbhs instead of n**3, so levels earned on the old
# curve come down to what each save's lifetime reaches on the new one.
class RecomputeTbhPrestige < ActiveRecord::Migration[8.1]
  def up
    TbhGame.where("prestige > 0").find_each do |game|
      level = TbhGame.prestige_level(game.lifetime)
      game.update_columns(prestige: level) if level < game.prestige
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
