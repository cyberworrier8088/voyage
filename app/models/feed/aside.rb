# frozen_string_literal: true

module Feed
  # The feed's side panel. Only ids are cached; rows are reloaded through the listed scopes so a devlog
  # rejected or an owner hidden inside the cache window drops out at once.
  class Aside
    TOP = 4
    NEW_TODAY = 3
    BUCKET = 5.minutes

    attr_reader :top_devlogs, :new_projects, :activity

    def self.current
      now = Time.current
      ids = Rails.cache.fetch([ "feed/aside", now.to_i / BUCKET.to_i ], expires_in: BUCKET) do
        { top: PopularPage.new(Devlog.publicly_listed, as_of: now, page: 1, per: TOP).devlogs.map(&:id),
          new: new_project_ids(now) }
      end
      new(**ids)
    end

    def self.new_project_ids(now)
      today = now.beginning_of_day
      Project.publicly_listed
             .where(id: Devlog.publicly_listed.where(created_at: today..now).select(:project_id))
             .where.not(id: Devlog.where(created_at: ...today).select(:project_id))
             .order(created_at: :desc, id: :desc).limit(NEW_TODAY).pluck(:id)
    end

    def initialize(top:, new:)
      by_id = Devlog.publicly_listed.where(id: top).includes(project: :user).index_by(&:id)
      @top_devlogs = top.filter_map { by_id[it] }
      projects = Project.publicly_listed.where(id: new).includes(:user).index_by(&:id)
      @new_projects = new.filter_map { projects[it] }
      @activity = DevlogActivity.for(@top_devlogs, viewer: nil)
    end

    def empty? = top_devlogs.empty? && new_projects.empty?
  end
end
