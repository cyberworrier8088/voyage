class SocializeFollowsLikesMentions < ActiveRecord::Migration[8.1]
  def up
    remove_foreign_key :follows, :users
    remove_index :follows, name: "index_follows_on_user_id_and_followable_type_and_followable_id"
    remove_index :follows, name: "index_follows_on_user_id"
    rename_column :follows, :user_id, :follower_id
    add_column :follows, :follower_type, :string
    execute "UPDATE follows SET follower_type = 'User'"
    change_column_null :follows, :follower_type, false
    add_index :follows, %i[follower_type follower_id followable_type followable_id],
              unique: true, name: "index_follows_on_follower_and_followable"
    add_index :follows, %i[follower_type follower_id], name: "index_follows_on_follower"

    create_table :likes do |t|
      t.references :liker, polymorphic: true, null: false, index: true
      t.references :likeable, polymorphic: true, null: false, index: true
      t.datetime :created_at, null: false
      t.index %i[liker_type liker_id likeable_type likeable_id], unique: true,
              name: "index_likes_on_liker_and_likeable"
    end

    create_table :mentions do |t|
      t.references :mentioner, polymorphic: true, null: false, index: true
      t.references :mentionable, polymorphic: true, null: false, index: true
      t.datetime :created_at, null: false
      t.index %i[mentioner_type mentioner_id mentionable_type mentionable_id], unique: true,
              name: "index_mentions_on_mentioner_and_mentionable"
    end

    create_table :devlog_comments do |t|
      t.references :devlog, null: false, foreign_key: true
      t.references :author, null: false, foreign_key: { to_table: :users }
      t.text :body, null: false
      t.timestamps
      t.index %i[devlog_id created_at]
    end
  end

  def down
    drop_table :devlog_comments
    drop_table :mentions
    drop_table :likes

    remove_index :follows, name: "index_follows_on_follower"
    remove_index :follows, name: "index_follows_on_follower_and_followable"
    remove_column :follows, :follower_type
    rename_column :follows, :follower_id, :user_id
    add_index :follows, :user_id
    add_index :follows, %i[user_id followable_type followable_id], unique: true
    add_foreign_key :follows, :users
  end
end
