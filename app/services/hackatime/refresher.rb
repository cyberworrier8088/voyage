# frozen_string_literal: true

module Hackatime
  # Repopulates the cached `counted_seconds` on a project's Hackatime links.
  #
  # Views read the cache and never call this inline, so a slow or dead
  # Hackatime cannot take a page down with it. Failures are returned, not
  # raised, because a stale number is a better outcome than a 500.
  class Refresher
    Result = Data.define(:ok, :error, :consistent, :account_seconds) do
      def ok? = ok
      # False means the per-project numbers may be lifetime totals rather than
      # windowed ones. Surfaced in the admin panel; see RESEARCH.md §3.
      def suspect_window? = ok && !consistent
    end

    def self.call(...) = new(...).call

    def initialize(project)
      @project = project
      @user = project.user
    end

    def call
      return failure("#{@user.display_name} has not connected Hackatime") unless @user.hackatime_connected?
      return failure("no linked Hackatime projects") if @project.hackatime_links.empty?

      data = client.windowed(start_date: @user.counting_start_on)
      by_name = data[:projects].index_by { |p| p.name.downcase }

      @project.hackatime_links.each do |link|
        match = by_name[link.hackatime_project_name.downcase]
        link.update!(counted_seconds: match&.total_seconds.to_i, counted_at: Time.current)
        refresh_ai_split(link)
      end

      Result.new(ok: true, error: nil, consistent: data[:consistent],
                 account_seconds: data[:account_seconds])
    rescue Client::Unauthorized => e
      # The token is dead. Clear it so the UI offers a reconnect instead of
      # failing the same way on every subsequent page load.
      @user.disconnect_hackatime!
      failure(e.message)
    rescue Client::Error => e
      failure(e.message)
    end

    private

    # The AI-coding share, one call per linked project so the review panel can
    # be filtered down to one of them.
    #
    # Its own rescue: the category split is extra, and an endpoint that is
    # unreachable or does not know this account must not cost the caller the
    # hours themselves. A link nobody could get a split for keeps whatever it
    # had, and `ai_seconds` stays null on one that never had any, which reads
    # as unknown rather than as none.
    def refresh_ai_split(link)
      return if @user.hackatime_user_id.blank?

      seconds = client.category_seconds(@user.hackatime_user_id,
                                        categories: HackatimeLink::AI_CATEGORIES,
                                        projects: [ link.hackatime_project_name ],
                                        start_date: @user.counting_start_on)
      # Nil is "Hackatime did not say", which has to stay unknown rather than
      # be written down as no AI time at all.
      return if seconds.nil?

      link.update!(ai_seconds: seconds, ai_counted_at: Time.current)
    rescue Client::Error => e
      Rails.logger.info("[hackatime] no category split for #{link.hackatime_project_name}: #{e.message}")
    end

    def client = @client ||= Client.new(@user.hackatime_access_token)

    def failure(message)
      Result.new(ok: false, error: message, consistent: true, account_seconds: nil)
    end
  end
end
