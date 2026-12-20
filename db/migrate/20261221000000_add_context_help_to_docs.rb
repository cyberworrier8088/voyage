class AddContextHelpToDocs < ActiveRecord::Migration[8.1]
  def change
    add_column :docs, :help_topic, :string
    add_column :docs, :help_summary, :string, limit: 160
    add_column :docs, :help_detail, :text
    add_index :docs, :help_topic, unique: true
  end
end
