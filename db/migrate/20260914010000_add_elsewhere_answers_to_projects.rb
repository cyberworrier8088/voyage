class AddElsewhereAnswersToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :submitted_elsewhere, :boolean
    add_column :projects, :elsewhere_programs, :string
  end
end
