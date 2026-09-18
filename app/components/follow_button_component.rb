# frozen_string_literal: true

class FollowButtonComponent < Ui::BaseComponent
  def initialize(viewer:, followable:, following: nil, follower_count: nil)
    @viewer = viewer
    @followable = followable
    @following = following
    @follower_count = follower_count
  end

  def render? = viewer.present? && viewer != owner

  private

  attr_reader :viewer, :followable

  def owner = followable.is_a?(Project) ? followable.user : followable

  def follow
    return @follow if defined?(@follow)

    @follow = @following == false ? nil : viewer.follows.find_by(followable: followable)
  end

  def follower_count = @follower_count || followable.follower_follows.count
end
