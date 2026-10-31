# frozen_string_literal: true

# The unique index means a given subject counts once per campaign and kind, so two ship steps need two distinct projects.
class CampaignStepAction < ApplicationRecord
  belongs_to :campaign_enrollment, inverse_of: :step_actions
  belongs_to :campaign_step, inverse_of: :actions
  belongs_to :subject, polymorphic: true

  enum :kind, CampaignStep.kinds, validate: true
end
