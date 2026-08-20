# frozen_string_literal: true

# Who is doing the thing, for code too deep to be handed the current user.
#
# Only the review history uses this, and only to name the actor on an entry it
# records from a model callback. Nothing is authorized off it: permission
# checks read `current_user` in the controller, where a missing session is a
# redirect rather than a silently unattributed write.
#
# Reset between requests by Rails. Nil outside one: a console fix or a seed
# run has no actor, and Project#record_edit treats that as "not something to
# tell a reviewer about".
class Current < ActiveSupport::CurrentAttributes
  attribute :actor
end
