# frozen_string_literal: true

# Hidden profiles count toward the overflow but are never drawn or linked.
class AvatarStackComponent < Ui::BaseComponent
  LIMIT = 8

  # total: the full count when users holds only a sample of them.
  # linked: false for stacks inside a button, where a link can't nest.
  def initialize(users:, limit: LIMIT, total: nil, size: :md, linked: true)
    @users = users
    @limit = limit
    @total = total || users.size
    @size = size
    @linked = linked
  end

  def render? = @total.positive?

  private

  def face_size = @size == :sm ? "h-5 w-5" : "h-7 w-7"

  def shown = @shown ||= @users.select(&:profile_visible?).first(@limit)

  def overflow = @total - shown.size
end
