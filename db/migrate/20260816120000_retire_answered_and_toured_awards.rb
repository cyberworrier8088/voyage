# frozen_string_literal: true

# Two award kinds are gone: 6, replying to a reviewer, which paid for typing,
# and 8, finishing the walkthrough, which is now the same act as finishing
# onboarding and is paid by kind 0. The rows have to go with them, or the enum
# raises on the next read.
class RetireAnsweredAndTouredAwards < ActiveRecord::Migration[8.1]
  def up
    execute "DELETE FROM awards WHERE kind IN (6, 8)"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
