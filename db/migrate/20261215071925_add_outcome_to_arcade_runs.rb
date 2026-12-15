class AddOutcomeToArcadeRuns < ActiveRecord::Migration[8.1]
  def up
    add_column :arcade_runs, :outcome, :string
    execute "UPDATE arcade_runs SET outcome = 'lit' WHERE game = 'lights' AND won"
  end

  def down
    remove_column :arcade_runs, :outcome
  end
end
