# frozen_string_literal: true

class CircuitMembership < ApplicationRecord
  belongs_to :circuit
  belongs_to :user

  validates :joined_at, presence: true

  scope :active, -> { where(left_at: nil) }

  def active? = left_at.nil?
end
