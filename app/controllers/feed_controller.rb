# frozen_string_literal: true

class FeedController < ApplicationController
  PER_PAGE = 20

  def show
    @tab = :explore
    render_feed Project.for_feed
  end

  def for_you
    @tab = :for_you
    followed = Project.where(id: current_user.followables_relation(Project))
    liked = Project.where(id: Devlog.where(id: current_user.likeables_relation(Devlog)).select(:project_id))
    render_feed followed.or(liked).for_feed
  end

  private

  def render_feed(scope)
    @projects = paginate(scope.includes(:hackatime_links, user: { avatar_attachment: :blob },
                                              screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD), per: PER_PAGE)
    @latest_devlogs = latest_devlog_per_project(@projects.map(&:id))
    @activity = DevlogActivity.for(@latest_devlogs.values, viewer: current_user)
    @followed_ids = current_user.follows.where(followable_type: "Project").pluck(:followable_id).to_set
    @follower_counts = Follow.where(followable_type: "Project", followable_id: @projects.map(&:id))
                             .group(:followable_id).count
    render :show
  end

  def latest_devlog_per_project(project_ids)
    return {} if project_ids.empty?

    ranked = Devlog.select("devlogs.*, ROW_NUMBER() OVER (PARTITION BY project_id " \
                           "ORDER BY created_at DESC, id DESC) AS rank")
                   .where(project_id: project_ids)
    Devlog.from(ranked, :devlogs).where(rank: 1).includes(media_attachment: AttachedMedia::DISPLAY_PRELOAD).index_by(&:project_id)
  end
end
