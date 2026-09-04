# frozen_string_literal: true

class Follow < ApplicationRecord
  FOLLOWABLE_TYPES = %w[User Project].freeze

  belongs_to :user
  belongs_to :followable, polymorphic: true

  validates :followable_type, inclusion: { in: FOLLOWABLE_TYPES }
  validates :followable_id, uniqueness: { scope: %i[user_id followable_type] }
  validate :not_own_thing
  # A page nobody can read shouldn't be followable either — same rule as
  # ProfileComment#the_page_is_readable.
  validate :the_target_is_visible, on: :create

  after_create_commit -> {
    kind = followable_type == "Project" ? :follow_project : :follow_user
    Campaigns::Progress.record!(user: user, kind: kind, subject: followable)
  }

  def self.following?(user, followable)
    return false if user.blank?

    exists?(user:, followable:)
  end

  private

  def not_own_thing
    return if user.blank? || followable.blank?

    owner = followable.is_a?(Project) ? followable.user : followable
    errors.add(:base, "You can't follow your own #{followable_type.downcase}.") if user == owner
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
