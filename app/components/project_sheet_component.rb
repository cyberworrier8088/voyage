# frozen_string_literal: true

# The owner's sheet carries the Hackatime rows and Refresh; anyone else's carries the follow
# button. Review state never appears here on either.
class ProjectSheetComponent < Ui::BaseComponent
  def initialize(project:, viewer:, owner:)
    @project = project
    @viewer = viewer
    @owner = owner
  end

  private

  attr_reader :project, :viewer, :owner

  def hours = project.counted_hours

  def approved_hours = project.approved_seconds.positive? ? project.approved_hours : nil

  def coins_pending? = owner && project.approved? && !project.reward_released?

  def followable? = viewer.present? && viewer != project.user
end
