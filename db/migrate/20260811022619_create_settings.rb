class CreateSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :settings do |t|
      # Singleton table: exactly one row, guarded by the unique index on
      # `singleton` below. See Setting.current.
      t.integer :singleton, null: false, default: 0

      t.boolean :submissions_locked, null: false, default: false
      t.string  :locked_message

      # Program-wide default start date, used for any user without their own
      # `hackatime_start_on` override.
      t.date :default_hackatime_start_on

      t.timestamps
    end

    add_index :settings, :singleton, unique: true
  end
end
