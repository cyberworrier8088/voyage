# frozen_string_literal: true

module CampaignTrailHelper
  TrailLanes = Data.define(:before, :forks, :after)

  # Splits a campaign's in-memory steps into the admin editor's lanes, so a form that failed to save
  # renders with every step where the admin left it.
  def trail_lanes(campaign)
    steps = campaign.steps.sort_by { |step| step.position.to_i }
    before = steps.take_while { |step| step.path.nil? }
    rest = steps.drop(before.size)
    after = rest.drop_while(&:path).reject(&:path)
    forks = campaign.paths.sort_by { |path| path.position.to_i }
                    .map { |path| [ path, rest.select { |step| step.path == path } ] }
    TrailLanes.new(before:, forks:, after:)
  end
end
