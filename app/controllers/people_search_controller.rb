# frozen_string_literal: true

class PeopleSearchController < ApplicationController
  throttle to: 120, within: 1.minute, by: -> { current_user.id },
           with: -> { head :too_many_requests }

  LIMIT = 5
  # pg_trgm can't narrow a two-character substring through its index, so text search waits for a third.
  TEXT_MIN_LENGTH = 3
  QUERY_MAX_LENGTH = 100

  def show
    @query = params[:q].to_s.strip.first(QUERY_MAX_LENGTH)
    return head :no_content if @query.length < Usernames::MIN_LENGTH

    @users = users.to_a
    @projects, @devlogs = @query.length >= TEXT_MIN_LENGTH ? [ projects.to_a, devlogs.to_a ] : [ [], [] ]
    render layout: false
  end

  private

  def users
    name = @query.downcase
    return User.none if name.length > Usernames::MAX_LENGTH

    User.publicly_visible.with_attached_avatar
        .where("lower(users.username) LIKE ?", "#{User.sanitize_sql_like(name)}%")
        .order(Arel.sql(User.sanitize_sql_array([ "lower(users.username) = ? DESC, users.username", name ])))
        .select(:id, :username, :portrait).limit(LIMIT)
  end

  def projects
    Project.publicly_listed
           .where("projects.title ILIKE ?", search_term(@query))
           .order(id: :desc).select("projects.id, projects.title, projects.status, users.username AS owner").limit(LIMIT)
  end

  def devlogs
    Devlog.publicly_listed.merge(Project.real)
          .where("devlogs.body ILIKE ?", search_term(@query))
          .order(id: :desc)
          .select("devlogs.id, devlogs.body, projects.title AS project_title",
                  Devlog.sanitize_sql_array([ "projects.status = ? AS project_draft", Project.statuses[:draft] ]))
          .limit(LIMIT)
  end
end
