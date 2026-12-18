# frozen_string_literal: true

class CampaignStep < ApplicationRecord
  MAX_GEMS = 5

  KIND_LABELS = {
    "ship_project" => "Ship a project",
    "write_devlogs" => "Write devlogs",
    "comment_on_profile" => "Comment on someone's profile",
    "comment_on_project" => "Comment on someone's devlog",
    "follow_user" => "Follow a user",
    "follow_project" => "Follow a project",
    "mutual_follow" => "Follow someone who follows you back",
    "leave_guestbook_sticker" => "Leave a guestbook sticker",
    "find_rainbow_pot" => "Find the pot of gold at a rainbow's end",
    "circuit_streak" => "Keep a circuit streak going",
    "like_devlog" => "Like someone's devlog",
    "save_shop_item" => "Save a shop item",
    "catch_fish" => "Catch a fish",
    "play_arcade_game" => "Play a Fairgrounds game",
    "beat_arcade_game" => "Beat a Fairgrounds game",
    "reach_arcade_target" => "Reach a target in a Fairgrounds game"
  }.freeze

  ARCADE_KINDS = %w[play_arcade_game beat_arcade_game reach_arcade_target].freeze

  # Progress is recorded by events, never backfilled: see Campaigns::Progress.record!.
  COUNTING_RULES = {
    "ship_project" => "This counts once the project passes ship certification.",
    "write_devlogs" => "Only devlogs with attached media (images/video) count!",
    "catch_fish" => "Only fish you catch after reaching this step count.",
    "play_arcade_game" => "Only games you finish after reaching this step count.",
    "beat_arcade_game" => "Only games you finish after reaching this step count.",
    "reach_arcade_target" => "Only games you finish after reaching this step count."
  }.freeze

  belongs_to :campaign, inverse_of: :steps
  belongs_to :path, class_name: "CampaignPath", foreign_key: :campaign_path_id, optional: true,
             inverse_of: :steps
  # Refusing the delete (rather than cascading) keeps the trail history of anyone who has already worked this step.
  has_many :actions, class_name: "CampaignStepAction", dependent: :restrict_with_error,
           inverse_of: :campaign_step
  has_many :completions, class_name: "CampaignStepCompletion", dependent: :restrict_with_error,
           inverse_of: :campaign_step
  belongs_to :prize_item, class_name: "ShopItem", optional: true

  # The admin form's path key: blank for a shared step, nil when the form didn't send one.
  attr_accessor :path_key

  # A prize step has no action: the member collects it on reaching it, see Campaigns::Progress.collect_prizes!.
  enum :kind, { ship_project: 0, write_devlogs: 1, comment_on_profile: 2,
                comment_on_project: 3, follow_user: 4, follow_project: 5, prize: 6,
                mutual_follow: 7, leave_guestbook_sticker: 8, find_rainbow_pot: 9, circuit_streak: 10,
                like_devlog: 11, save_shop_item: 12, catch_fish: 13, play_arcade_game: 14,
                beat_arcade_game: 15, reach_arcade_target: 16 }, validate: true

  validates :position, presence: true,
            numericality: { greater_than_or_equal_to: 1, only_integer: true }
  validates :requirement, numericality: { greater_than_or_equal_to: 1, only_integer: true }
  validates :descriptor, presence: true, length: { maximum: 200 }
  validates :coins, numericality: { equal_to: 0 }
  validates :gems, numericality: { in: 0..MAX_GEMS, only_integer: true }
  validates :min_members, numericality: { only_integer: true, in: Circuit::MIN_SIZE..Circuit::MAX_SIZE,
                                          message: "must be between #{Circuit::MIN_SIZE} and #{Circuit::MAX_SIZE}" },
            if: :circuit_streak?
  validates :min_hours, numericality: { only_integer: true, in: 1..100 }, allow_nil: true
  validates :prize, inclusion: { in: ->(_) { CampaignPrize.all.map(&:to_s) } }, allow_blank: true
  validate :path_belongs_to_campaign
  validate :prize_item_is_campaign_only
  validate :prize_holds_a_reward, if: :prize?
  validates :arcade_game, inclusion: { in: ->(_) { Arcade::GAMES.keys } }, allow_nil: true
  validates :arcade_game, inclusion: { in: ->(_) { Arcade.beatable_keys }, message: "can't be beaten" },
            allow_nil: true, if: :beat_arcade_game?
  validates :arcade_game, presence: true, if: :reach_arcade_target?
  validates :arcade_target, numericality: { only_integer: true, greater_than_or_equal_to: 1 },
            if: :reach_arcade_target?
  validate :arcade_variant_belongs_to_game

  normalizes :prize, with: ->(value) { value.presence }

  before_validation :name_after_prizes, if: :prize?
  before_validation -> { self.min_members = circuit_streak? ? (min_members || Circuit::MIN_SIZE) : nil }
  before_validation -> { self.min_hours = nil unless ship_project? }
  before_validation :keep_arcade_fields_for_kind
  before_destroy :refuse_while_people_are_on_it

  def kind_label = KIND_LABELS.fetch(kind, kind.to_s.humanize)

  def counting_rule
    return "Each ship of at least #{min_hours} hours counts once it passes ship certification, reships included." if min_hours

    COUNTING_RULES[kind]
  end

  # A ship counts only if that review round approved at least min_hours.
  def counts_ship?(approved_seconds) = min_hours.nil? || approved_seconds.to_i >= min_hours * 3600

  def arcade? = ARCADE_KINDS.include?(kind)

  # A blank game means any game, and a blank variant any board size.
  def counts_run?(run)
    return false if arcade_game && run.game != arcade_game
    return false if arcade_variant && run.variant != arcade_variant
    return Arcade.beaten?(run) if beat_arcade_game?
    return Arcade.reached?(run, arcade_target) if reach_arcade_target?

    true
  end

  def shared? = campaign_path_id.nil?

  def prize_entry = CampaignPrize.parse(prize)

  def rewarding? = coins.positive? || gems.positive? || prize.present? || prize_item_id.present?

  def prize_names = [ prize_item&.name, prize_entry&.listed_name ].compact

  private

  def name_after_prizes
    names = prize_names + [ (coins.to_i.positive? ? "#{coins} coins" : nil),
                            (gems.to_i.positive? ? "#{gems} gems" : nil) ].compact
    self.descriptor = names.to_sentence.presence || "Prize"
  end

  def prize_item_is_campaign_only
    return if prize_item.nil?
    return errors.add(:prize_item, "can only be given by a prize step") unless prize?
    return if prize_item.campaign_only? && prize_item.deleted_at.nil?

    errors.add(:prize_item, "must be a campaign-only shop item")
  end

  def prize_holds_a_reward
    errors.add(:base, "A prize step needs a shop item, a cosmetic or gems.") unless rewarding?
  end

  def keep_arcade_fields_for_kind
    self.arcade_game = arcade? ? arcade_game.presence : nil
    self.arcade_variant = arcade_game && Arcade.game(arcade_game)&.dig(:variants)&.any? ? arcade_variant.presence : nil
    self.arcade_target = nil unless reach_arcade_target?
  end

  def arcade_variant_belongs_to_game
    return if arcade_variant.nil? || Arcade.variant?(arcade_game, arcade_variant)

    errors.add(:arcade_variant, :inclusion)
  end

  def path_belongs_to_campaign
    return if path.nil? || path.campaign == campaign

    errors.add(:path, "belongs to another campaign")
  end

  # An untouched step that is someone's next step still has people on it; removing it would leave them with no step to finish.
  def refuse_while_people_are_on_it
    return unless campaign.enrollments.where.not(status: :completed).exists?

    errors.add(:base, "Steps can't be removed while people are on this campaign.")
    throw :abort
  end
end
