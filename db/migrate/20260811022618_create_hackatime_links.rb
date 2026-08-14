class CreateHackatimeLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :hackatime_links do |t|
      t.references :project, null: false, foreign_key: true

      # Hackatime identifies projects by name, not by a numeric id, so the
      # projects endpoint returns names. Store the name we were given.
      t.string :hackatime_project_name, null: false

      # Cached from the API so views never block on a network call. Always
      # already scoped to the owning user's start date; see
      # Hackatime::Client#projects.
      t.integer  :counted_seconds, null: false, default: 0
      t.datetime :counted_at

      t.timestamps
    end

    # One project can't link the same Hackatime project twice.
    add_index :hackatime_links, [ :project_id, :hackatime_project_name ],
              unique: true, name: "index_hackatime_links_on_project_and_name"
  end
end
