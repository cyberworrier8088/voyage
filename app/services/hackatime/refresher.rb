# frozen_string_literal: true

module Hackatime
  class Refresher
    Result = Data.define(:ok, :error, :consistent, :account_seconds) do
      def ok? = ok
      # False means per-project numbers may be lifetime totals, not windowed ones.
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

      @project.hackatime_links.each do |link|
        match = matching_project(data[:projects], link.hackatime_project_name)
        link.update!(counted_seconds: match&.total_seconds.to_i, counted_at: Time.current)
        refresh_ai_split(link)
      end

      Result.new(ok: true, error: nil, consistent: data[:consistent],
                 account_seconds: data[:account_seconds])
    rescue Client::Unauthorized => e
      record_trust_level
      @user.disconnect_hackatime!
      failure(e.message)
    rescue Client::Error => e
      failure(e.message)
    end

    private

    # Names that differ only by case are separate Hackatime projects.
    def matching_project(projects, name)
      exact = projects.find { |p| p.name == name }
      return exact if exact

      loose = projects.select { |p| p.name.casecmp?(name) }
      loose.first if loose.one?
    end

    def refresh_ai_split(link)
      return if @user.hackatime_user_id.blank?

      seconds = client.category_seconds(@user.hackatime_user_id,
                                        categories: HackatimeLink::AI_CATEGORIES,
                                        projects: [ link.hackatime_project_name ],
                                        start_date: @user.counting_start_on)
      return if seconds.nil?

      link.update!(ai_seconds: seconds, ai_counted_at: Time.current)
    rescue Client::Error => e
      Rails.logger.info("[hackatime] no category split for #{link.hackatime_project_name}: #{e.message}")
    end

    # The token is about to be dropped, so this is the last chance to learn whether the refusal was a ban.
    def record_trust_level
      @user.record_hackatime_trust!(client.trust_level)
    rescue Client::Error
      nil
    end

    def client = @client ||= Client.new(@user.hackatime_access_token)

    def failure(message)
      Result.new(ok: false, error: message, consistent: true, account_seconds: nil)
    end
  end
end
