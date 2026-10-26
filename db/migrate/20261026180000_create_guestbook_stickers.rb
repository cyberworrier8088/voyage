# Idempotent: an earlier version of this migration ran under 20261026120000 on some databases.
class CreateGuestbookStickers < ActiveRecord::Migration[8.1]
  def change
    reversible { |dir| dir.up { drop_table :guestbook_signatures, if_exists: true } }

    create_table :guestbook_stickers, if_not_exists: true do |t|
      t.references :user, null: false, foreign_key: true
      t.references :placer, null: false, foreign_key: { to_table: :users }
      t.string :kind, null: false
      t.decimal :x, precision: 5, scale: 4, null: false
      t.decimal :y, precision: 5, scale: 4, null: false
      t.integer :rotation, null: false, default: 0
      t.timestamps
    end
    add_index :guestbook_stickers, [ :user_id, :placer_id, :kind ], unique: true, if_not_exists: true

    create_table :sticker_grants, if_not_exists: true do |t|
      t.references :user, null: false, foreign_key: true
      t.string :key, null: false
      t.references :source, polymorphic: true
      t.references :actor, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :sticker_grants, [ :user_id, :key ], unique: true, if_not_exists: true

    add_column :campaigns, :reward_sticker, :string, if_not_exists: true
  end
end
