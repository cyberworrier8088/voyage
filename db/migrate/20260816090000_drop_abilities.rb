# frozen_string_literal: true

# Skill points are gone. Nobody is asked to spend a pool on the way in, nothing
# grants a point, and no page draws one, so the columns behind all of that go
# with the feature rather than lingering as four integers nobody reads.
#
# The step column keeps its numbering. `abilities` was 1 and the two steps
# after it were 2 and 3; renumbering would mean rewriting every row rather than
# only the ones actually parked on the step that no longer exists.
class DropAbilities < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE users SET onboarding_step = 2 WHERE onboarding_step = 1"

    remove_column :users, :might
    remove_column :users, :craft
    remove_column :users, :wits
    remove_column :users, :spirit

    remove_column :awards, :ability
    remove_column :awards, :ability_points
  end

  def down
    add_column :users, :might, :integer
    add_column :users, :craft, :integer
    add_column :users, :wits, :integer
    add_column :users, :spirit, :integer

    add_column :awards, :ability, :string
    add_column :awards, :ability_points, :integer, default: 0, null: false
  end
end
