# frozen_string_literal: true

module Feed
  # Cover image for each project without a screenshot: the newest image on its listed devlogs, else the
  # newest available Lapse thumbnail. Values are image_tag sources (a variant, a blob URL, or a Lapse URL).
  class ProjectCovers
    def self.for(projects) = new(projects).covers

    attr_reader :covers

    def initialize(projects)
      ids = projects.reject(&:screenshot_viewable?).map(&:id)
      @covers = {}
      return if ids.empty?

      images(ids).each { |media| @covers[media.cover_project_id] = media.record.media_for_display(media) }
      missing = ids - @covers.keys
      timelapses(missing).each { |timelapse| @covers[timelapse.cover_project_id] = timelapse.thumbnail_url } if missing.any?
    end

    private

    def listed_devlogs(ids) = Devlog.publicly_listed.where(project_id: ids).select(:id)

    def images(ids)
      ActiveStorage::Attachment
        .select("DISTINCT ON (devlogs.project_id) active_storage_attachments.*, devlogs.project_id AS cover_project_id")
        .joins(:blob)
        .joins("JOIN devlogs ON devlogs.id = active_storage_attachments.record_id")
        .where(record_type: "Devlog", name: "media", record_id: listed_devlogs(ids))
        .where("active_storage_blobs.content_type LIKE 'image/%'")
        .order(Arel.sql("devlogs.project_id, devlogs.created_at DESC, devlogs.id DESC, active_storage_attachments.id"))
        .preload(:record, AttachedMedia::DISPLAY_PRELOAD)
    end

    def timelapses(ids)
      DevlogTimelapse
        .select("DISTINCT ON (devlogs.project_id) devlog_timelapses.*, devlogs.project_id AS cover_project_id")
        .joins(:devlog)
        .where(devlog_id: listed_devlogs(ids), unavailable_at: nil)
        .where.not(playback_url: [ nil, "" ]).where.not(thumbnail_url: [ nil, "" ])
        .order(Arel.sql("devlogs.project_id, devlogs.created_at DESC, devlogs.id DESC, " \
                        "devlog_timelapses.recorded_at DESC NULLS LAST, devlog_timelapses.id DESC"))
    end
  end
end
