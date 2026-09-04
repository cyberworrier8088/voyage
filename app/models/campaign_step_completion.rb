# frozen_string_literal: true

class CampaignStepCompletion < ApplicationRecord
  belongs_to :campaign_enrollment, inverse_of: :step_completions
  belongs_to :campaign_step, inverse_of: :completions
end
