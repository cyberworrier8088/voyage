# frozen_string_literal: true

module Hackatime
  # Fills a ship snapshot from Hackatime's stats endpoint, one windowed total per linked project
  # plus its AI-coding share. All or nothing: a failed call leaves the snapshot unfetched with the error on it.
  class SnapshotFetch
    Result = Data.define(:ok, :error) do
      def ok? = ok
    end

    def self.call(...) = new(...).call

    def initialize(snapshot)
      @snapshot = snapshot
      # A deleted project can be restored still submitted, so its ship is fetched all the same.
      @user = Project.including_deleted.find(snapshot.project_id).user
    end

    def call
      if @snapshot.link_names.empty?
        @snapshot.record_fetch!([])
        return Result.new(ok: true, error: nil)
      end
      return failure("#{@user.display_name} has not connected Hackatime") unless @user.hackatime_connected?
      return failure("no Hackatime account id on file") if @user.hackatime_user_id.blank?

      @snapshot.record_fetch!(@snapshot.link_names.map { |name| row_for(name) })
      Result.new(ok: true, error: nil)
    rescue Client::Unauthorized => e
      @user.disconnect_hackatime!
      failure(e.message)
    rescue Client::Error => e
      failure(e.message)
    end

    private

    # Each filtered total counts overlapping heartbeats once, so design and timelapse time minus their combined total
    # is the time both recorded. Hackatime can't filter by language, and design tools that aren't art tools also send
    # `designing`, so their time is assumed to be in the overlap and taken off it.
    def row_for(name)
      art_languages = art_languages_for(name)
      art = art_languages.values.sum
      lapse = seconds_for(name, categories: HackatimeLink::LAPSE_CATEGORIES)
      design = seconds_for(name, categories: HackatimeLink::ART_CATEGORIES)
      both = seconds_for(name, categories: HackatimeLink::ART_CATEGORIES + HackatimeLink::LAPSE_CATEGORIES)
      other_design = [ design - art, 0 ].max
      { "name" => name, "seconds" => seconds_for(name), "ai_seconds" => seconds_for(name, ai: true),
        "art_seconds" => art, "art_languages" => art_languages, "lapse_seconds" => lapse,
        "art_overlap_seconds" => (design + lapse - both - other_design).clamp(0, [ art, lapse ].min) }
    end

    def seconds_for(name, ai: false, categories: (HackatimeLink::AI_CATEGORIES if ai))
      total = client.stats_seconds(@user.hackatime_user_id, projects: [ name ],
                                   categories: categories,
                                   start_date: @snapshot.window_start_at,
                                   end_date: @snapshot.window_end_at)
      raise Client::Error, "Hackatime answered without a total for #{name}" if total.nil?

      total
    end

    # Hackatime doesn't share editor names, but the Aseprite, Blender and Figma plugins report their own language.
    def art_languages_for(name)
      client.language_seconds(@user.hackatime_user_id, projects: [ name ],
                              start_date: @snapshot.window_start_at, end_date: @snapshot.window_end_at)
            .select { |language, seconds| HackatimeLink::ART_LANGUAGES.include?(language.downcase) && seconds.positive? }
    end

    def client = @client ||= Client.new(@user.hackatime_access_token)

    def failure(message)
      @snapshot.update!(fetch_error: message)
      Result.new(ok: false, error: message)
    end
  end
end
