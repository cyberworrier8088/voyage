# frozen_string_literal: true

class AddHackatimeTrustToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :hackatime_trust_level, :string
    add_column :users, :hackatime_trust_checked_at, :datetime
    add_column :users, :hackatime_ban_overridden_at, :datetime
  end
end
