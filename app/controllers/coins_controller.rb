# frozen_string_literal: true

# What you have earned, and what earned it.
#
# Everything here is derived from the ledger at request time and nothing is
# cached: the numbers are integer sums over one indexed column, and a second
# copy of a number somebody cares about is how a display drifts from an audit
# trail.
class CoinsController < ApplicationController
  # Long enough to answer "what moved this recently", short enough that the
  # page is not a second timeline. The full history is a later surface if
  # anybody asks for one.
  LEDGER_LIMIT = 12

  def show
    @ledger_entries = current_user.ledger_entries.readable.newest_first.limit(LEDGER_LIMIT).includes(:source)
  end
end
