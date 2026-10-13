# frozen_string_literal: true

module Admin
  class CircuitsController < BaseController
    def index
      @setting = Setting.current
      formed = CircuitMembership.active.group(:circuit_id).having("COUNT(*) >= ?", Circuit::MIN_SIZE).select(:circuit_id)
      @active_count = Circuit.active.where(id: formed).count
      @forming_count = Circuit.active.count - @active_count
      ended = CircuitWeek.where(status: [ :completed, :missed ])
      @weeks_completed = ended.completed.count
      @weeks_missed = ended.missed.count
      @weeks_pending = CircuitWeek.pending.count
      @completion_rate = ended.count.zero? ? nil : (@weeks_completed * 100.0 / ended.count).round
      @coins_paid = LedgerEntry.where(kind: [ :circuit_completed, :circuit_reversed ]).sum(:coins)
      @leaderboard = paginate(Circuit.active.by_streak.includes(:members), per: 25)
    end
  end
end
