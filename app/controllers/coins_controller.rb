# frozen_string_literal: true

class CoinsController < ApplicationController
  def show
    @entries = paginate(current_user.ledger_entries.where.not(coins: 0).or(current_user.ledger_entries.where.not(gems: 0))
                                    .order(created_at: :desc, id: :desc).preload(:source))
  end
end
