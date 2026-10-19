class CreateAnnouncements < ActiveRecord::Migration[8.1]
  def up
    create_table :announcements do |t|
      t.string :title, null: false
      t.text :body, null: false
      t.boolean :published, null: false, default: false
      t.datetime :published_at
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :announcements, :published_at

    add_column :users, :announcements_read_at, :datetime

    execute <<~SQL
      INSERT INTO announcements (title, body, published, published_at, created_at, updated_at)
      SELECT 'Patch notes', patch_notes, TRUE, COALESCE(patch_notes_published_at, NOW()), NOW(), NOW()
      FROM settings
      WHERE patch_notes IS NOT NULL AND patch_notes <> ''
    SQL

    remove_column :settings, :patch_notes
    remove_column :settings, :patch_notes_published_at
  end

  def down
    add_column :settings, :patch_notes, :text
    add_column :settings, :patch_notes_published_at, :datetime
    remove_column :users, :announcements_read_at
    drop_table :announcements
  end
end
