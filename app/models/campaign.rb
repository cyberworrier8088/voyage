# frozen_string_literal: true

# Publishing requires the full reward set so a participant can never finish a campaign that has nothing to hand out.
class Campaign < ApplicationRecord
  RARITIES = { common: 0, rare: 1, legendary: 2 }.freeze

  enum :badge_rarity, RARITIES, validate: true, prefix: :badge

  has_many :steps, -> { order(:position) }, class_name: "CampaignStep",
           dependent: :destroy, inverse_of: :campaign
  has_many :enrollments, class_name: "CampaignEnrollment", dependent: :restrict_with_error,
           inverse_of: :campaign
  belongs_to :reward_item, class_name: "ShopItem", optional: true

  accepts_nested_attributes_for :steps, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["descriptor"].blank? && attrs["kind"].blank? }

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true
  validates :gem_reward, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :region_id, uniqueness: true,
            inclusion: { in: ->(_) { WorldMap::STATES.map { |s| s["id"] } } }
  validate :step_positions_distinct
  validate :steps_stay_while_people_are_enrolled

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
      progress: ->(user) { [ enrollments.find_by(user: user)&.step_completions&.count.to_i, steps.size ] }
    )
  end

  def started_count = enrollments.count

  def completed_count = enrollments.completed.count

  def publish!
    errors.add(:base, "It needs at least two ship-a-project steps.") if steps.ship_project.count < 2
    errors.add(:base, "It needs a badge name and glyph.") if badge_name.blank? || badge_glyph.blank?
    if reward_item.nil? || !reward_item.pictured?
      errors.add(:base, "It needs a merch reward with a picture.")
    end
    return false if errors.any?

    update!(published_at: Time.current)
  end

  def unpublish! = update!(published_at: nil)

  def step_positions_distinct
    positions = steps.reject(&:marked_for_destruction?).map(&:position)
    errors.add(:base, "Steps can't share a position.") if positions.uniq.length != positions.length
  end
  private :step_positions_distinct

  # The nested form destroys steps with destroy!, so the step's own before_destroy would raise instead of showing an error.
  def steps_stay_while_people_are_enrolled
    return unless steps.any?(&:marked_for_destruction?) && enrollments.where.not(status: :completed).exists?

    errors.add(:base, "Steps can't be removed while people are on this campaign.")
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
