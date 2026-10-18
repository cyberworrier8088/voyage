class AddShareCardDigestToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :share_card_digest, :string
  end
end
