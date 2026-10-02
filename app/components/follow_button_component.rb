# frozen_string_literal: true

class FollowButtonComponent < Ui::BaseComponent
  # `following:` is the viewer's Follow when the caller already loaded it, false when there is none.
  def initialize(viewer:, followable:, following: nil, follower_count: nil)
    @viewer = viewer
    @followable = followable
    @following = following
    @follower_count = follower_count
  end

  # A class, not an id: the feed can show the same project's button on several cards.
  def self.target(followable) = ActionView::RecordIdentifier.dom_id(followable, :follow)

  def render? = viewer.present? && viewer != owner

  private

  attr_reader :viewer, :followable

  def owner = followable.is_a?(Project) ? followable.user : followable

  def follow
    return @follow if defined?(@follow)

    @follow =
      case @following
      when false then nil
      when Follow then @following
      else viewer.follows.find_by(followable: followable)
      end
  end

  def follower_count = @follower_count || followable.follower_follows.count
end
