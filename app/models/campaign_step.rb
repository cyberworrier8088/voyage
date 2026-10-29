# frozen_string_literal: true

class CampaignStep < ApplicationRecord
  KIND_LABELS = {
    "ship_project" => "Ship a project",
    "write_devlogs" => "Write devlogs",
    "comment_on_profile" => "Comment on someone's profile",
    "comment_on_project" => "Comment on someone's devlog",
    "follow_user" => "Follow a user",
    "follow_project" => "Follow a project"
  }.freeze

  belongs_to :campaign, inverse_of: :steps
  belongs_to :path, class_name: "CampaignPath", foreign_key: :campaign_path_id, optional: true,
             inverse_of: :steps
  # Refusing the delete (rather than cascading) keeps the trail history of anyone who has already worked this step.
  has_many :actions, class_name: "CampaignStepAction", dependent: :restrict_with_error,
           inverse_of: :campaign_step
  has_many :completions, class_name: "CampaignStepCompletion", dependent: :restrict_with_error,
           inverse_of: :campaign_step

  # The admin form's path key: blank for a shared step, nil when the form didn't send one.
  attr_accessor :path_key

  enum :kind, { ship_project: 0, write_devlogs: 1, comment_on_profile: 2,
                comment_on_project: 3, follow_user: 4, follow_project: 5 }, validate: true

  validates :position, presence: true,
            numericality: { greater_than_or_equal_to: 1, only_integer: true }
  validates :requirement, numericality: { greater_than_or_equal_to: 1, only_integer: true }
  validates :descriptor, presence: true, length: { maximum: 200 }
  validates :coins, :gems, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :prize, inclusion: { in: ->(_) { CampaignPrize.all.map(&:to_s) } }, allow_blank: true
  validate :path_belongs_to_campaign

  normalizes :prize, with: ->(value) { value.presence }

  before_destroy :refuse_while_people_are_on_it

  def kind_label = KIND_LABELS.fetch(kind, kind.humanize)

  def shared? = campaign_path_id.nil?

  def prize_entry = CampaignPrize.parse(prize)

  def rewarding? = coins.positive? || gems.positive? || prize.present?

  private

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
