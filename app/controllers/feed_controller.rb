# frozen_string_literal: true

class FeedController < ApplicationController
  skip_before_action :require_authentication!, except: :for_you
  throttle_reads

  PROJECTS_PER = 24
  DEVLOG_PRELOAD = [
    { media_attachments: AttachedMedia::DISPLAY_PRELOAD },
    :timelapses,
    { project: [ :hackatime_links, { user: { avatar_attachment: :blob } },
                 { screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD } ] }
  ].freeze

  def show
    @tab = :latest
    latest Devlog.publicly_listed
  end

  def popular
    @tab = :popular
    page = Feed::PopularPage.new(Devlog.publicly_listed, as_of: as_of, page: params[:page])
    render_devlogs page.devlogs, (popular_feed_path(as_of: as_of_param, page: page.page + 1) if page.more?)
  end

  def for_you
    @tab = :for_you
    followed = Devlog.where(project_id: followed_ids("Project"))
                     .or(Devlog.where(user_id: followed_ids("User")))
    latest followed.publicly_listed, per_project: nil
  end

  def projects
    @tab = :projects
    page = [ params[:page].to_i, 1 ].max
    rows = Project.for_feed(as_of).includes(:hackatime_links, user: { avatar_attachment: :blob },
                                                              screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)
                  .offset((page - 1) * PROJECTS_PER).limit(PROJECTS_PER + 1).to_a
    @projects = rows.first(PROJECTS_PER)
    @covers = Feed::ProjectCovers.for(@projects)
    @view = list_view("gallery")
    @next_url = projects_feed_path(as_of: as_of_param, page: page + 1, view: @view) if rows.size > PROJECTS_PER
    render_page
  end

  private

  def list_view_cookie = action_name == "projects" ? :feed_projects_view : :feed_view

  def latest(scope, per_project: Feed::LatestPage::PER_PROJECT)
    page = Feed::LatestPage.new(scope, cursor: params[:after], per_project: per_project)
    render_devlogs page.devlogs, (url_for(after: page.next_cursor, only_path: true) if page.next_cursor)
  end

  def render_devlogs(devlogs, next_url)
    ActiveRecord::Associations::Preloader.new(records: devlogs, associations: DEVLOG_PRELOAD).call
    owner_ids = devlogs.map { it.project.user_id }.uniq
    @devlogs = devlogs
    @activity = DevlogActivity.for(devlogs, viewer: current_user)
    @follows = if signed_in?
      current_user.follows.where(followable_type: "User", followable_id: owner_ids).index_by(&:followable_id)
    else
      {}
    end
    @follower_counts = Follow.where(followable_type: "User", followable_id: owner_ids)
                             .group(:followable_id).count
    @next_url = next_url
    unless turbo_frame_request?
      @view = list_view
      first_page = params[:after].blank? && params[:page].to_i <= 1
      @aside = Feed::Aside.current if @view == "list" && first_page
      @first_devlog_prompt = @tab == :latest && first_page && signed_in? && !Devlog.exists?(user_id: current_user.id)
    end
    render_page
  end

  def render_page
    if turbo_frame_request?
      render partial: "feed/more"
    else
      render :show
    end
  end

  def followed_ids(type) = current_user.follows.where(followable_type: type).select(:followable_id)

  # A later page carries the first page's time, so new activity can't reorder what is still to come.
  def as_of
    @as_of ||= begin
      at = Time.zone.at(0, params[:as_of].to_i, :usec) if params[:as_of].to_s.match?(/\A\d{1,18}\z/)
      now = Time.current
      at && at <= now ? at : now
    end
  end

  def as_of_param = (as_of.to_r * 1_000_000).to_i
end
