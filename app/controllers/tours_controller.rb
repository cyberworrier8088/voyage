# frozen_string_literal: true

# Marks a walkthrough seen, whether skipped or finished (treated the same so
# a dismissed walk never resurfaces). Unknown `key` is a 400, not a silent
# no-op, so a renamed walk fails loudly instead of never marking seen.
class ToursController < ApplicationController
  def create
    key = (params[:key].presence || "walkthrough").to_sym
    column = Ui::TourComponent::SEEN_COLUMNS[key]
    return head :bad_request if column.nil?

    mark(column)
    # Onboarding completes here, not on the form's last step: seeing the
    # walkthrough (even skipped) is what counts, not finishing it.
    LedgerEntry.grant!(user: current_user, kind: :onboarding_completed) if key == :walkthrough

    head :no_content
  end

  private

  def mark(column)
    return if current_user.public_send(column).present?

    current_user.update!(column => Time.current)
  end
end
