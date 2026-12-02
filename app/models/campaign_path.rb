# frozen_string_literal: true

class CampaignPath < ApplicationRecord
  include NpcPortrait

  belongs_to :campaign, inverse_of: :paths
  has_many :steps, -> { order(:position) }, class_name: "CampaignStep", dependent: :restrict_with_error,
           inverse_of: :path
  has_many :enrollments, class_name: "CampaignEnrollment", dependent: :restrict_with_error,
           inverse_of: :path

  # Lets a step on the admin form point at a path that has no id until the form is saved.
  attr_writer :key

  validates :name, presence: true, length: { maximum: 40 }
  validates :position, presence: true,
            numericality: { greater_than_or_equal_to: 1, only_integer: true }

  def key = @key.presence || id&.to_s
end
