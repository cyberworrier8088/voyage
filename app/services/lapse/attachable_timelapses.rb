# frozen_string_literal: true

module Lapse
  # The owner's own timelapses that one devlog may show. A timelapse belongs to the project through the
  # Hackatime project Lapse synced it to, and goes on one devlog only.
  class AttachableTimelapses
    Entry = Data.define(:timelapse, :blocker) do
      def selectable? = blocker.nil?
    end

    Result = Data.define(:entries, :synced_elsewhere, :error) do
      def ok? = error.nil?

      def selectable = entries.select(&:selectable?).map(&:timelapse)
    end

    def self.call(project, devlog: nil) = new(project, devlog:).call

    def initialize(project, devlog: nil)
      @project = project
      @devlog = devlog
      @user = project.user
    end

    def call
      found = Client.new(access_token: user.lapse_access_token).my_timelapses
      mine = devlog ? devlog.timelapses.pluck(:lapse_id).to_set : Set.new
      taken = DevlogTimelapse.where(lapse_id: found.map(&:id)).pluck(:lapse_id).to_set - mine
      synced_elsewhere = 0

      entries = found.filter_map do |timelapse|
        attached = mine.include?(timelapse.id)
        next if timelapse.visibility == "FAILED_PROCESSING" || taken.include?(timelapse.id)
        next if !attached && counting_start && timelapse.created_at < counting_start

        if timelapse.hackatime_project.present? && !names.include?(timelapse.hackatime_project)
          synced_elsewhere += 1
          next
        end

        Entry.new(timelapse:, blocker: attached ? nil : blocker_for(timelapse))
      end
      Result.new(entries:, synced_elsewhere:, error: nil)
    rescue Client::Error => e
      Rails.logger.warn("[lapse] no timelapses to attach for project #{project.id}: #{e.message}")
      Result.new(entries: [], synced_elsewhere: 0, error: e.message)
    end

    private

    attr_reader :project, :devlog, :user

    def blocker_for(timelapse)
      return :processing if timelapse.processing?
      return :not_synced if timelapse.hackatime_project.blank?

      :unlisted unless timelapse.public?
    end

    def names = @names ||= project.hackatime_links.map(&:hackatime_project_name).to_set

    def counting_start = @counting_start ||= user.counting_start_on&.in_time_zone&.beginning_of_day
  end
end
