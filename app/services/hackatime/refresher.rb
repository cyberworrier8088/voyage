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

    def client = @client ||= Client.new(@user.hackatime_access_token)

    def failure(message)
      Result.new(ok: false, error: message, consistent: true, account_seconds: nil)
    end
  end
end
