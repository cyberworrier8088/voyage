class DropProjectComments < ActiveRecord::Migration[8.1]
  def up
    drop_table :project_comments
  end

  def down
    create_table :project_comments do |t|
      t.references :project, null: false, foreign_key: true
      t.references :author, null: false, foreign_key: { to_table: :users }
      t.text :body, null: false
      t.timestamps
    end
  end
end
