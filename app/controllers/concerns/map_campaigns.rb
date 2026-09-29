# frozen_string_literal: true

module MapCampaigns
  extend ActiveSupport::Concern

  Panel = Data.define(:region, :campaign, :enrollment, :users_by_step, :finishers, :points,
                      :frame, :narrow, :side, :bounds)

  private

  # Every published campaign is rendered onto the one map page, so zooming from region to region
  # never waits on the server; the page only fetches again when a form changes something.
  def load_map_campaigns
    @regions = WorldMap::STATES
    @active_enrollment = current_user.campaign_enrollments.active.includes(:campaign).first
    campaigns = Campaign.published.includes(:steps, reward_item: { image_attachment: :blob }).index_by(&:region_id)
    @unlocked_region_ids = campaigns.keys.to_set
    @map_panels = @regions.filter_map do |region|
      campaign = campaigns[region["id"]] or next
      users_by_step, finishers = trail_positions(campaign)
      side, frame = zoom_frame(region)
      Panel.new(region: region, campaign: campaign,
                enrollment: current_user.campaign_enrollments.find_by(campaign: campaign),
                users_by_step: users_by_step, finishers: finishers,
                points: WorldMap.trail_points(region, campaign.steps.size + 1),
                frame: frame, narrow: narrow_frame(region), side: side,
                bounds: region_bounds(region).values_at(0, 2, 1, 3).join(" "))
    end
  end

  def trail_positions(campaign)
    steps = campaign.steps.to_a
    users_by_step = Hash.new { |hash, key| hash[key] = [] }
    finishers = []
    campaign.enrollments.includes(:user, :step_completions).find_each do |enrollment|
      if enrollment.completed?
        finishers << enrollment.user
      else
        done = enrollment.step_completions.map(&:campaign_step_id).to_set
        step = steps.find { |s| done.exclude?(s.id) }
        users_by_step[step.id] << enrollment.user if step
      end
    end
    [ users_by_step, finishers ]
  end

  def region_bounds(region)
    points = region["polygons"].flatten(1)
    min_x, max_x = points.map(&:first).minmax
    min_y, max_y = points.map(&:last).minmax
    [ min_x, max_x, min_y, max_y ]
  end

  def zoom_frame(region)
    min_x, max_x, min_y, max_y = region_bounds(region)
    center_x = (min_x + max_x) / 2.0
    center_y = (min_y + max_y) / 2.0
    side = center_x < WorldMap::WIDTH / 2 ? :right : :left
    width = [ (max_x - min_x) / 0.52, (max_y - min_y) * 1.3 * WorldMap::ASPECT ].max
    width = [ width, WorldMap::WIDTH ].min
    height = width / WorldMap::ASPECT
    x = center_x - width * (side == :right ? 0.35 : 0.65)
    y = center_y - height / 2
    x = x.clamp(0, WorldMap::WIDTH - width)
    y = y.clamp(0, WorldMap::HEIGHT - height)
    [ side, [ x, y, width, height ].map { |n| n.round(2) }.join(" ") ]
  end

  def narrow_frame(region)
    min_x, max_x, min_y, max_y = region_bounds(region)
    side = [ [ max_x - min_x, max_y - min_y ].max / 0.8, WorldMap::HEIGHT ].min
    x = ((min_x + max_x) / 2.0 - side / 2).clamp(0, WorldMap::WIDTH - side)
    y = ((min_y + max_y) / 2.0 - side / 2).clamp(0, WorldMap::HEIGHT - side)
    [ x, y, side, side ].map { |n| n.round(2) }.join(" ")
  end
end
