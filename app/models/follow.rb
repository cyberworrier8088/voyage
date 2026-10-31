# frozen_string_literal: true

class Follow < Socialization::ActiveRecordStores::Follow
  FOLLOWABLE_TYPES = %w[User Project].freeze

  validates :followable_type, inclusion: { in: FOLLOWABLE_TYPES }
  validates :followable_id, uniqueness: { scope: %i[follower_type follower_id followable_type] }
  validate :not_own_thing
  # A page nobody can read shouldn't be followable either — same rule as ProfileComment#the_page_is_readable.
  validate :the_target_is_visible, on: :create

  after_create_commit -> {
    kind = followable_type == "Project" ? :follow_project : :follow_user
    Campaigns::Progress.record!(user: follower, kind: kind, subject: followable)
    Quests::Weekly.settle!(follower)
  }
  after_create_commit :record_mutual_follow, if: -> { followable_type == "User" }
  after_create_commit :notify_owner
  after_destroy_commit -> { Quests::Weekly.unsettle!(follower, at: created_at) }

  def self.following?(user, followable)
    return false if user.blank?

    follows?(user, followable)
  end

  private

  def record_mutual_follow
    return unless Follow.exists?(follower: followable, followable: follower)

    Campaigns::Progress.record!(user: follower, kind: :mutual_follow, subject: followable)
    Campaigns::Progress.record!(user: followable, kind: :mutual_follow, subject: follower)
  end

  def notify_owner
    routes = Notification.routes
    name = follower.display_name
    if followable.is_a?(Project)
      Notification.batch!(user: followable.user, kind: :follow, subject: followable, actor: follower,
                          path: routes.project_path(followable)) do |others|
        "#{Notification.with_others(name, others)} followed #{followable.title}"
      end
    else
      path = follower.username.present? ? routes.profile_path(follower.username) : routes.overview_path
      Notification.batch!(user: followable, kind: :follow, subject: followable, actor: follower, path: path) do |others|
        "#{Notification.with_others(name, others)} followed you"
      end
    end
  end

  def not_own_thing
    return if follower.blank? || followable.blank?

    owner = followable.is_a?(Project) ? followable.user : followable
    errors.add(:base, "You can't follow your own #{followable_type.downcase}.") if follower == owner
  end

  def the_target_is_visible
    visible =
      case followable
      when User then followable.profile_visible?
      when Project then followable.publicly_viewable?
      end
    errors.add(:base, "That page is not available.") unless visible
  end
end
