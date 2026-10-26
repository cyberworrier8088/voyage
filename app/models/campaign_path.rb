# frozen_string_literal: true

class CampaignPath < ApplicationRecord
  belongs_to :campaign, inverse_of: :paths
  has_many :steps, -> { order(:position) }, class_name: "CampaignStep", dependent: :restrict_with_error,
           inverse_of: :path
  has_many :enrollments, class_name: "CampaignEnrollment", dependent: :restrict_with_error,
           inverse_of: :path

  validates :name, presence: true, length: { maximum: 40 }
  validates :position, presence: true,
            numericality: { greater_than_or_equal_to: 1, only_integer: true }
end
