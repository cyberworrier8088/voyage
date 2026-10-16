# frozen_string_literal: true

# The newest few things a user did that other people can see: joining, levelling up, shipping,
# devlogs they wrote, and likes and comments they left on other people's devlogs and profiles.
class ProfileActivity
  LIMIT = 5

  Item = Data.define(:kind, :at, :record)

  def self.for(user, limit: LIMIT) = new(user, limit: limit).items

  def initialize(user, limit:)
    @user = user
    @limit = limit
  end

  def items
    [ joined, level_ups, ships, devlogs, devlog_comments, likes, profile_comments ].flatten
                                                        .sort_by { |item| [ item.at, item.record.id ] }
                                                        .reverse.first(@limit)
  end

  private

  def joined = Item.new(kind: :joined, at: @user.created_at, record: @user)

  def level_ups
    LevelUp.recent(limit: @limit, user: @user).map { |row| Item.new(kind: :level_up, at: row.at, record: row) }
  end

  def ships
    wrap(:ship, ProjectEvent.where(kind: %i[shipped reshipped], project: @user.projects.kept.real)
                            .order(created_at: :desc, id: :desc).limit(@limit).includes(:project))
  end

  def devlogs
    wrap(:devlog, @user.devlogs.publicly_listed.newest_first.limit(@limit).includes(:project))
  end

  def devlog_comments
    wrap(:devlog_comment, visible_targets(DevlogComment.where(author: @user).where.not(devlog: @user.devlogs)
                                                       .joins(devlog: { project: :user }))
                            .newest_first.limit(@limit).includes(devlog: { project: :user }))
  end

  def likes
    wrap(:like, visible_targets(Like.where(liker: @user, likeable_type: "Devlog")
                                    .joins("INNER JOIN devlogs ON devlogs.id = likes.likeable_id " \
                                           "INNER JOIN projects ON projects.id = devlogs.project_id " \
                                           "INNER JOIN users ON users.id = projects.user_id"))
                  .order(created_at: :desc, id: :desc).limit(@limit).includes(likeable: { project: :user }))
  end

  def profile_comments
    wrap(:profile_comment, ProfileComment.where(author: @user).where.not(user: @user)
                                         .joins(:user).merge(User.publicly_visible)
                                         .newest_first.limit(@limit).includes(:user))
  end

  # Likes and comments on a rejected devlog, a deleted project or a hidden account stay off the page.
  def visible_targets(relation)
    relation.where(projects: { deleted_at: nil })
            .where.not(devlogs: { status: Devlog.statuses[:rejected] })
            .merge(User.publicly_visible)
  end

  def wrap(kind, records) = records.map { |record| Item.new(kind: kind, at: record.created_at, record: record) }
end
