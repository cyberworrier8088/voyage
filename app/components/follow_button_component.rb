# frozen_string_literal: true

class FollowButtonComponent < Ui::BaseComponent
  def initialize(viewer:, followable:)
    @viewer = viewer
    @followable = followable
  end

  def render? = viewer.present? && viewer != owner

  private

  attr_reader :viewer, :followable

  def owner = followable.is_a?(Project) ? followable.user : followable

  def follow = @follow ||= viewer.follows.find_by(followable: followable)

  def follower_count = followable.follower_follows.count
end
