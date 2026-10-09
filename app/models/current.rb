# frozen_string_literal: true

# Never used for authorization (that reads current_user in the controller); nil outside a request (console/seed).
class Current < ActiveSupport::CurrentAttributes
  attribute :actor
  attribute :settings
end
