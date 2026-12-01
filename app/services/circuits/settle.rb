# frozen_string_literal: true

module Circuits
  # Works out who is gold for a week and pays the week out once everyone is. A member is gold when the
  # week's hours, scaled by each covering review's approved share, reach the threshold. Runs from the
  # approval, revert and correction hooks, and from the circuit page for weeks still pending.
  class Settle
    def self.call(...) = new(...).call

    # Every non-open week the project's owner is counted in; the caller's action must not fail on this.
    def self.for_project(project)
      CircuitWeek.joins(:members)
                 .where(circuit_week_members: { user_id: project.user_id, left_at: nil })
                 .where(status: [ :pending, :completed ]).distinct.find_each { |week| call(week) }
    rescue StandardError => e
      Sentry.capture_exception(e, extra: { project_id: project.id })
    end

    # Ends an open week: one last look at the hours, the rate pinned, then blue-or-not decides it.
    def self.close!(week)
      return unless week.open? && week.ended?

      unanswered = week.counted_members.includes(:user).count do |member|
        next false unless member.refreshed_at.nil? || member.refreshed_at < week.ends_at || !member.logged?

        !Refresh.call(member, force: true) && !member.logged? && member.user.hackatime_connected?
      end
      # Hackatime being down at close shouldn't miss the week; the hourly sweep tries again for a day.
      return if unanswered.positive? && Time.current < week.ends_at + CLOSE_RETRY_FOR

      week.with_lock do
        return unless week.open?

        counted = week.counted_members.to_a
        # Nobody left to keep it with: the week never counted.
        if counted.size < Circuit::MIN_SIZE
          week.destroy!
          return
        end

        week.update!(coins_per_member: Setting.current.circuit_coins_per_member,
                     status: counted.all?(&:logged?) ? :pending : :missed)
      end

      call(week) if week.pending?
      week.circuit.recount_streak!
    end

    def initialize(week)
      @week = week
      @newly_gold = []
      @paid = {}
      @completed = []
      @unsettled = false
    end

    def call
      return false unless @week.pending? || @week.completed?
      # The round is over: weeks stay as they were, whether still waiting on a review or already paid.
      return false if Circuit.round_over?

      threshold = Setting.current.circuit_threshold_seconds

      @week.transaction do
        @week.lock!
        members = @week.counted_members.to_a
        # Too few left to keep it with, so it can't be completed; a week already paid stays paid.
        if members.size < Circuit::MIN_SIZE
          @week.update!(status: :missed, settled_at: Time.current) if @week.pending?
          next
        end
        members.each { |member| settle_member(member, threshold) }

        if members.all?(&:gold?)
          complete!(members) unless @week.completed?
        elsif @week.completed?
          @week.update!(status: :pending)
        end
        # Left unsettled when Hackatime couldn't answer for someone, so the tick looks again.
        @week.update!(settled_at: @unsettled ? nil : Time.current)
      end

      CircuitTickJob.set(wait: RETRY_AFTER).perform_later(@week.circuit_id) if @unsettled
      @week.circuit.recount_streak!
      @completed.each { Campaigns::Progress.record!(user: it.user, kind: :circuit_streak, subject: @week) }
      announce
      true
    end

    RETRY_AFTER = 15.minutes
    CLOSE_RETRY_FOR = 1.day

    private

    def settle_member(member, threshold)
      approved = approved_seconds_for(member)
      if approved.nil?
        @unsettled = true
        return
      end

      was_gold = member.gold?
      gold = approved >= threshold
      member.update!(approved_seconds: approved, approved_at: gold ? (member.approved_at || Time.current) : nil)

      @newly_gold << member if gold && !was_gold
      reverse_bonus(member) if was_gold && !gold
    end

    def complete!(members)
      @week.update!(status: :completed)
      @completed = members
      coins = @week.coins_per_member * members.size
      members.each do |member|
        next unless member.user.can_earn?

        entry = LedgerEntry.grant!(user: member.user, kind: :circuit_completed, source: @week, coins: coins)
        @paid[member] = entry.coins if entry
      end
    end

    # Only this member's bonus comes back; teammates keep theirs.
    def reverse_bonus(member)
      grant = LedgerEntry.where(user: member.user, kind: :circuit_completed, source: @week)
                         .order(:generation).last
      return if grant.nil?

      LedgerEntry.reverse!(grant, actor: nil,
                           reason: "Hours for the #{@week.label_in_sentence} no longer cover the circuit.")
    end

    # Nil when Hackatime could not say, so the member keeps their last known standing.
    def approved_seconds_for(member)
      member.breakdown.sum do |row|
        seconds = row["seconds"].to_i
        next 0 if seconds.zero?

        project = Project.including_deleted.find_by(id: row["project_id"])
        next 0 if project.nil?

        reviews = project.hour_reviews.live.where.not(ship_snapshot_id: nil).includes(:ship_snapshot)
                         .select { |review| overlaps?(review.ship_snapshot) }
        reviews.sum { |review| covered_seconds(member, row, review) * share(review) }
      end.round
    rescue Hackatime::Client::Unauthorized
      member.user.disconnect_hackatime!
      nil
    rescue Hackatime::Client::Error => e
      Rails.logger.info("[circuits] coverage for #{member.user.display_name} not settled: #{e.message}")
      nil
    end

    def share(review) = review.tracked_seconds.zero? ? 0.0 : review.approved_seconds.fdiv(review.tracked_seconds)

    def overlaps?(snapshot)
      snapshot.window_start_at < @week.ends_at && snapshot.window_end_at > @week.starts_at
    end

    # A snapshot that spans the whole week covers every second already counted; a partial one needs its
    # own look-up, kept on the row so the same window is never fetched twice.
    # Capped at what the review saw, so time Hackatime adds to the window after the ship can't count.
    def covered_seconds(member, row, review)
      [ window_seconds(member, row, review), review.tracked_seconds ].min
    end

    def window_seconds(member, row, review)
      snapshot = review.ship_snapshot
      return row["seconds"].to_i if snapshot.window_start_at <= @week.starts_at && snapshot.window_end_at >= @week.ends_at

      cached = row.dig("windows", review.id.to_s)
      return cached.to_i if cached

      from = [ snapshot.window_start_at, @week.starts_at ].max
      to = [ snapshot.window_end_at, @week.ends_at - 1.second ].min
      seconds = Refresh.new(member).seconds_for(row["names"], from: from, to: to)
      row["windows"] = (row["windows"] || {}).merge(review.id.to_s => seconds)
      member.update!(breakdown: member.breakdown)
      seconds
    end

    def announce
      @newly_gold.each do |member|
        next if @paid.key?(member)

        Notification.record!(
          user: member.user, kind: :circuit, subject: @week.circuit,
          title: "You're gold for the #{@week.label_in_sentence}",
          body: "Your approved hours cover the week. You get the coins once the rest of the circuit is approved too.",
          path: Notification.routes.circuit_path
        )
        Notices.circuit_gold(member)
      end

      @paid.each do |member, coins|
        Notification.record!(
          user: member.user, kind: :circuit, subject: @week.circuit,
          title: "#{@week.circuit.name} finished the #{@week.label_in_sentence}",
          body: "Everyone's hours are approved: #{coins} #{'coin'.pluralize(coins)} are yours.",
          path: Notification.routes.circuit_path
        )
        Notices.circuit_completed(member, coins: coins)
      end
    end
  end
end
