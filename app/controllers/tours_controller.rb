# frozen_string_literal: true

# "I have been shown round." Written once per walk, however it closes: skipped
# and finished mean the same thing here, because a walk that comes back after
# somebody dismissed it is a walk they will dismiss angrily.
#
# `key` says which walk. An unknown one is a 400 rather than a silent no-op, so
# a renamed walk fails where it is wrong instead of never being marked seen.
class ToursController < ApplicationController
  def create
    key = (params[:key].presence || "walkthrough").to_sym
    column = Ui::TourComponent::SEEN_COLUMNS[key]
    return head :bad_request if column.nil?

    mark(column)
    # Onboarding is not finished until somebody has been shown round, so the
    # entry for finishing it is written here rather than at the last step of
    # the form. Skipping counts: being shown round once is the act, not
    # sitting through it. Only the first walk pays; the rest are explanations.
    LedgerEntry.grant!(user: current_user, kind: :onboarding_completed) if key == :walkthrough

    head :no_content
  end

  private

  def mark(column)
    return if current_user.public_send(column).present?

    current_user.update!(column => Time.current)
  end
end
