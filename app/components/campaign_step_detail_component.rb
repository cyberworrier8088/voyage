# frozen_string_literal: true

# One hidden section per trail stop, shown in the region panel when its stop is clicked.
class CampaignStepDetailComponent < Ui::BaseComponent
  include CampaignStepStates

  def initialize(campaign:, enrollment:, crowds:)
    @campaign = campaign
    @enrollment = enrollment
    @crowds = crowds
  end

  private

  attr_reader :campaign, :enrollment, :crowds

  def steps = @steps ||= campaign.steps.to_a

  def finishers = crowds.finished(campaign)

  def users_on(step) = crowds.on_step(step)

  def detail(step)
    [ kind_hint(step), ("#{step.requirement} needed" if counted?(step)) ].compact.join(" · ")
  end

  def section_id(index) = "map-step-#{campaign.id}-#{index}"
end
