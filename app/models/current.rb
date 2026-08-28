# frozen_string_literal: true

# Actor for code too deep to be handed current_user directly — used only to
# attribute review-history entries written from model callbacks. Never used
# for authorization (that reads current_user in the controller). Nil outside
# a request (console/seed), which Project#record_edit treats as unattributed.
class Current < ActiveSupport::CurrentAttributes
  attribute :actor
end
