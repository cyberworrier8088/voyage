# frozen_string_literal: true

# Hidden profiles count toward the overflow but are never drawn or linked.
class AvatarStackComponent < Ui::BaseComponent
  LIMIT = 8

  def initialize(users:, limit: LIMIT)
    @users = users
    @limit = limit
  end

  def render? = @users.any?

  private

  def shown = @shown ||= @users.select(&:profile_visible?).first(@limit)

  def overflow = @users.size - shown.size
end
