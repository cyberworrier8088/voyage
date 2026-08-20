class AddHourReviews < ActiveRecord::Migration[8.1]
  def change
    # Null rather than 0: the stats endpoint can be unreachable or silent about
    # a project, and "we do not know the AI split" is not "there is none".
    change_table :hackatime_links, bulk: true do |t|
      t.integer :ai_seconds
      t.datetime :ai_counted_at
    end

    # One row per approval round. A reship is reviewed again, and the round
    # only ever covers the hours tracked since the previous round, so the whole
    # history has to be kept rather than a running total on the project.
    create_table :hour_reviews do |t|
      t.references :project, null: false, foreign_key: true
      t.references :reviewer, null: true, foreign_key: { to_table: :users }

      # Cumulative seconds Hackatime reported when this round was decided, and
      # what the round before it saw. The difference is the window under review.
      t.integer :tracked_seconds, null: false, default: 0
      t.integer :previous_tracked_seconds, null: false, default: 0
      # The same pair for AI-coded seconds, cumulative for the same reason: the
      # window's AI time is the difference, so a reship cannot be charged again
      # for AI hours an earlier round already discounted.
      t.integer :ai_seconds, null: false, default: 0
      t.integer :previous_ai_seconds, null: false, default: 0
      # Whether the third-of-the-time rule was applied to this round.
      t.boolean :ai_reduced, null: false, default: true

      # What the platform worked out, and what the reviewer actually approved.
      # They differ only when somebody typed a different number, which is why
      # the justification is required in that case and stored beside it.
      t.integer :computed_seconds, null: false, default: 0
      t.integer :approved_seconds, null: false, default: 0
      t.text :justification

      # The row this round wrote in the YSWS base, and the round before it, so
      # a reship's record links back to the ship it followed.
      t.string :airtable_record_id
      t.datetime :exported_at

      t.timestamps
    end

    add_index :hour_reviews, [ :project_id, :created_at ]
  end
end
