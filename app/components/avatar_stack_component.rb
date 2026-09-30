# frozen_string_literal: true

# Hidden profiles count toward the overflow but are never drawn or linked.
class AvatarStackComponent < Ui::BaseComponent
  LIMIT = 8

  # total: the full count when users holds only a sample of them.
  def initialize(users:, limit: LIMIT, total: nil)
    @users = users
    @limit = limit
    @total = total || users.size
  end

  def render? = @total.positive?

  private

  def shown = @shown ||= @users.select(&:profile_visible?).first(@limit)

  def overflow = @total - shown.size
end
