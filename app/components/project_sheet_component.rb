# frozen_string_literal: true

# The owner's sheet carries the Hackatime rows and Refresh. Review state never appears here.
class ProjectSheetComponent < Ui::BaseComponent
  def initialize(project:, owner:)
    @project = project
    @owner = owner
  end

  private

  attr_reader :project, :owner

  def hours = project.counted_hours

  def approved_hours = project.approved_seconds.positive? ? project.approved_hours : nil

  def coins_pending? = owner && project.approved? && !project.reward_released?
end
