class CreateDevlogTimelapses < ActiveRecord::Migration[8.1]
  def change
    create_table :devlog_timelapses do |t|
      t.references :devlog, null: false, foreign_key: true
      t.string :lapse_id, null: false
      t.string :name, null: false, default: ""
      t.string :hackatime_project, null: false
      t.string :playback_url
      t.string :thumbnail_url
      t.float :duration, null: false, default: 0
      t.datetime :recorded_at, null: false
      t.datetime :checked_at
      t.datetime :unavailable_at
      t.timestamps
    end

    add_index :devlog_timelapses, :lapse_id, unique: true
  end
end
