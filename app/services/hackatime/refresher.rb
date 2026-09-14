# frozen_string_literal: true

module Hackatime
  # Repopulates the cached `counted_seconds` on a project's Hackatime links.
  # Views only read the cache; failures return instead of raising so a
  # stale number beats a 500.
  class Refresher
    Result = Data.define(:ok, :error, :consistent, :account_seconds) do
      def ok? = ok
      # False means per-project numbers may be lifetime totals, not windowed
      # ones. Surfaced in the admin panel; see docs/integrations.md.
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
      # Clear the dead token so the UI offers a reconnect instead of
      # failing the same way on every page load.
      @user.disconnect_hackatime!
      failure(e.message)
    rescue Client::Error => e
      failure(e.message)
    end

    private

    # Own rescue: the category split is extra data, so a failure here must
    # not cost the caller the main hours total. Failed links just keep their
    # prior ai_seconds (or stay null, meaning unknown rather than zero).
    def refresh_ai_split(link)
      return if @user.hackatime_user_id.blank?

      seconds = client.category_seconds(@user.hackatime_user_id,
                                        categories: HackatimeLink::AI_CATEGORIES,
                                        projects: [ link.hackatime_project_name ],
                                        start_date: @user.counting_start_on)
      # nil means "Hackatime didn't say" — stays unknown, not zero AI time.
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
