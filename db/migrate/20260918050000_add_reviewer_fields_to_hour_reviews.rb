class AddReviewerFieldsToHourReviews < ActiveRecord::Migration[8.1]
  def change
    add_column :hour_reviews, :alternate_tracking, :text
  end
end
