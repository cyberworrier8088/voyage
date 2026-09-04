# frozen_string_literal: true

# Overlapping character portraits, each linked to its profile. Hidden
# profiles are counted in the overflow but never drawn or linked.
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
