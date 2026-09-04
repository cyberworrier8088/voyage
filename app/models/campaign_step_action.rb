# frozen_string_literal: true

# One qualifying act consumed by a step: the unique index means a given
# project, profile or followed thing counts once per campaign and kind, so
# two ship steps need two distinct projects.
class CampaignStepAction < ApplicationRecord
  belongs_to :campaign_enrollment, inverse_of: :step_actions
  belongs_to :campaign_step, inverse_of: :actions
  belongs_to :subject, polymorphic: true
end
