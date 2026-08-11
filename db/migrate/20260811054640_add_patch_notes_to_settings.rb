class AddPatchNotesToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :patch_notes, :text
    add_column :settings, :patch_notes_published_at, :datetime
  end
end
