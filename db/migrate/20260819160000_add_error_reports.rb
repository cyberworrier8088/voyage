class AddErrorReports < ActiveRecord::Migration[8.1]
  def change
    # Things that failed where nobody was watching: a job that ran out of
    # retries, an export that never landed. Deduplicated on a fingerprint, so
    # one broken integration is one row with a count rather than a page of the
    # same line.
    create_table :error_reports do |t|
      t.string :source, null: false
      t.text :message, null: false
      t.text :details
      t.string :fingerprint, null: false
      t.references :subject, polymorphic: true, null: true
      t.integer :occurrences, null: false, default: 1
      t.datetime :first_seen_at, null: false
      t.datetime :last_seen_at, null: false
      # Cleared by an admin who has dealt with it. Set back to null if the same
      # failure happens again, because a recurrence is not a dealt-with one.
      t.datetime :dismissed_at

      t.timestamps
    end

    add_index :error_reports, :fingerprint, unique: true
    add_index :error_reports, [ :dismissed_at, :last_seen_at ]
  end
end
