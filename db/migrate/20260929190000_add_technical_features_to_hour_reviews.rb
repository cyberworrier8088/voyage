# frozen_string_literal: true

class AddTechnicalFeaturesToHourReviews < ActiveRecord::Migration[8.1]
  def change
    add_column :hour_reviews, :technical_features, :text
  end
end
