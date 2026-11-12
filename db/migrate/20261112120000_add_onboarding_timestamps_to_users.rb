class AddOnboardingTimestampsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :onboarded_at, :datetime
    add_column :users, :onboarding_skipped_at, :datetime
    add_column :users, :hackatime_connected_at, :datetime
  end
end
