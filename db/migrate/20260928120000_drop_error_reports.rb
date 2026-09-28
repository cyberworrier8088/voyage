class DropErrorReports < ActiveRecord::Migration[8.1]
  def up
    drop_table :error_reports
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
