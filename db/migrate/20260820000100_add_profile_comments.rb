class AddProfileComments < ActiveRecord::Migration[8.1]
  def change
    create_table :profile_comments do |t|
      # The page it is on, and the person who wrote it. Both cascade nowhere:
      # a deleted account takes its own words with it, which is the only
      # answer that works when the authors are minors.
      t.references :user, null: false, foreign_key: true
      t.references :author, null: false, foreign_key: { to_table: :users }
      t.text :body, null: false
      t.timestamps
    end

    # The page reads newest first and never by author, so this is the index.
    add_index :profile_comments, [ :user_id, :created_at ]
  end
end
