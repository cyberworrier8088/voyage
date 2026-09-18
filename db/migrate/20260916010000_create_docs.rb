class CreateDocs < ActiveRecord::Migration[8.1]
  def change
    create_table :docs do |t|
      t.string :title, null: false
      t.string :slug, null: false
      t.string :heading, null: false
      t.text :body, null: false
      t.integer :audience, null: false, default: 0
      t.boolean :public_access, null: false, default: false
      t.boolean :published, null: false, default: false
      t.integer :position, null: false, default: 0
      t.references :updated_by, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :docs, :slug, unique: true
    add_index :docs, [ :heading, :position, :title ]
  end
end
