# frozen_string_literal: true

class Like < Socialization::ActiveRecordStores::Like
  LIKEABLE_TYPES = %w[Devlog].freeze

  validates :likeable_type, inclusion: { in: LIKEABLE_TYPES }
  validates :likeable_id, uniqueness: { scope: %i[liker_type liker_id likeable_type] }
  validate :not_own_thing
  validate :the_target_is_visible, on: :create

  after_create_commit :notify_owner
  after_create_commit -> { Quests::Weekly.settle!(liker) }
  after_destroy_commit -> { Quests::Weekly.unsettle!(liker, at: created_at) }

  private

  def notify_owner
    devlog = likeable
    path = Notification.routes.project_path(devlog.project, anchor: ActionView::RecordIdentifier.dom_id(devlog))
    Notification.batch!(user: devlog.user, kind: :like, subject: devlog, actor: liker, path: path) do |others|
      "#{Notification.with_others(liker.display_name, others)} liked your devlog for #{devlog.project.title}"
    end
  end

  def not_own_thing
    return if liker.blank? || likeable.blank?

    errors.add(:base, "You can't like your own devlog.") if liker == likeable.user
  end

  def the_target_is_visible
    errors.add(:base, "That page is not available.") unless likeable&.project&.publicly_viewable?
  end
end
