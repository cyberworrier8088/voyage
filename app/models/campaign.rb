# frozen_string_literal: true

# Publishing requires the full reward set so a participant can never finish a campaign that has nothing to hand out.
class Campaign < ApplicationRecord
  RARITIES = { common: 0, rare: 1, legendary: 2 }.freeze

  enum :badge_rarity, RARITIES, validate: true, prefix: :badge

  has_many :steps, -> { order(:position) }, class_name: "CampaignStep",
           dependent: :destroy, inverse_of: :campaign
  has_many :paths, -> { order(:position) }, class_name: "CampaignPath",
           dependent: :destroy, inverse_of: :campaign
  has_many :enrollments, class_name: "CampaignEnrollment", dependent: :restrict_with_error,
           inverse_of: :campaign
  belongs_to :reward_item, class_name: "ShopItem", optional: true

  accepts_nested_attributes_for :steps, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["descriptor"].blank? && attrs["kind"].blank? }
  accepts_nested_attributes_for :paths, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["name"].blank? && attrs["description"].blank? }

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true
  validates :gem_reward, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  normalizes :reward_sticker, with: -> { it.presence }
  validates :reward_sticker, inclusion: { in: ->(_) { Stickers.special_keys } }, allow_nil: true
  validates :region_id, uniqueness: true,
            inclusion: { in: ->(_) { WorldMap::STATES.map { |s| s["id"] } } }
  validate :step_positions_distinct
  validate :steps_stay_while_people_are_enrolled
  validate :fork_is_one_block
  validate :removed_paths_are_empty

  scope :published, -> { where.not(published_at: nil) }

  # Merch fields edited on the campaign form write through to a hidden ShopItem the reward order is later placed against.
  attr_accessor :merch_name, :merch_description, :merch_image, :merch_fulfilment_instructions

  def published? = published_at.present?

  def region = WorldMap::STATES.find { |s| s["id"] == region_id }

  def region_name = region&.fetch("name", nil) || "Region #{region_id}"

  def badge_key = "campaign_#{id}"

  def badge_entry
    Badges::Entry.new(
      key: badge_key,
      name: badge_name.presence || "#{title} Campaign",
      condition: "Finish every step of #{title}.",
      rarity: badge_rarity.to_sym,
      glyph: badge_glyph.presence || "✦",
      earned: ->(user) { enrollments.completed.exists?(user: user) },
      progress: ->(user) do
        enrollment = enrollments.find_by(user: user)
        [ enrollment&.step_completions&.count.to_i, route_for(enrollment).size ]
      end
    )
  end

  def forked? = paths.any?

  def shared_steps = steps.reject(&:campaign_path_id)

  def steps_before_fork = steps.take_while { |step| step.campaign_path_id.nil? }

  def steps_after_fork = steps.drop_while { |step| step.campaign_path_id.nil? }.drop_while(&:campaign_path_id)

  def steps_on(path) = steps.select { |step| step.campaign_path_id == path.id }

  # The steps one member walks: shared steps, the given path's steps in the fork's place, shared steps again.
  def route(path)
    return steps.to_a if path.nil? && !forked?

    path ||= paths.first
    steps_before_fork + steps_on(path) + steps_after_fork
  end

  def route_for(enrollment) = route(enrollment&.path)

  def started_count = enrollments.count

  def completed_count = enrollments.completed.count

  def publish!
    errors.add(:base, "It needs at least two ship-a-project steps on every path.") if fewest_ship_steps < 2
    errors.add(:base, "Every path needs at least one step.") if paths.any? { |path| steps_on(path).empty? }
    errors.add(:base, "It needs a badge name and glyph.") if badge_name.blank? || badge_glyph.blank?
    if reward_item.nil? || !reward_item.pictured?
      errors.add(:base, "It needs a merch reward with a picture.")
    end
    return false if errors.any?

    update!(published_at: Time.current)
  end

  def unpublish! = update!(published_at: nil)

  def fewest_ship_steps
    shared = shared_steps.count(&:ship_project?)
    return shared unless forked?

    shared + paths.map { |path| steps_on(path).count(&:ship_project?) }.min
  end
  private :fewest_ship_steps

  def step_positions_distinct
    positions = steps.reject(&:marked_for_destruction?).map(&:position)
    errors.add(:base, "Steps can't share a position.") if positions.uniq.length != positions.length
  end
  private :step_positions_distinct

  # Path steps must sit together in position order, so every route is shared, one path, shared.
  def fork_is_one_block
    kept = steps.reject(&:marked_for_destruction?).sort_by(&:position)
    forked = kept.map { |step| step.campaign_path_id.present? }
    return unless forked.drop_while(&:!).drop_while(&:itself).any?

    errors.add(:base, "Path steps have to sit together, between the shared steps.")
  end
  private :fork_is_one_block

  # The nested form destroys paths with destroy!, which would raise on a path that still has steps or enrollments.
  def removed_paths_are_empty
    kept = steps.reject(&:marked_for_destruction?)
    paths.select(&:marked_for_destruction?).each do |path|
      next unless kept.any? { |step| step.campaign_path_id == path.id } || path.enrollments.exists?

      errors.add(:base, "#{path.name} still has steps or members on it, so it can't be removed.")
    end
  end
  private :removed_paths_are_empty

  # The nested form destroys steps with destroy!, so the step's own before_destroy would raise instead of showing an error.
  def steps_stay_while_people_are_enrolled
    removing = steps.any?(&:marked_for_destruction?) || paths.any?(&:marked_for_destruction?)
    return unless removing && enrollments.where.not(status: :completed).exists?

    errors.add(:base, "Steps and paths can't be removed while people are on this campaign.")
  end
  private :steps_stay_while_people_are_enrolled

  def save_reward_item!
    return if merch_name.blank? && merch_description.blank? &&
              merch_image.blank? && merch_fulfilment_instructions.blank?

    item = reward_item || build_reward_item(status: :hidden, gem_cost: 0)
    item.name = merch_name if merch_name.present?
    item.description = merch_description if merch_description.present?
    item.fulfilment_instructions = merch_fulfilment_instructions if merch_fulfilment_instructions.present?
    item.image.attach(merch_image) if merch_image.present?
    item.save!
    update!(reward_item: item) if reward_item_id != item.id
  end
end
