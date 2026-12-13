# frozen_string_literal: true

class RenamePrizeStepsAfterZeroedCoins < ActiveRecord::Migration[8.1]
  def up
    CampaignStep.reset_column_information
    CampaignStep.where(kind: :prize).find_each do |step|
      step.send(:name_after_prizes)
      step.update_columns(descriptor: step.descriptor) if step.descriptor_changed?
    end
  end

  def down; end
end
