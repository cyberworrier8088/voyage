# frozen_string_literal: true

# The first time a member reached a step that leaves no other record, for the stats funnel.
class FunnelEvent < ApplicationRecord
  KEYS = %w[
    first_project_question_shown
    first_project_idea_yes
    first_project_idea_no
    first_project_starter_picked
    first_project_form_shown
    first_project_form_invalid
  ].freeze

  belongs_to :user

  def self.record(user, key, data = {})
    raise ArgumentError, "unknown funnel event #{key}" unless KEYS.include?(key)

    insert_all([ { user_id: user.id, key: key, data: data, occurred_at: Time.current } ], unique_by: %i[user_id key])
  end

  def self.tracked_since = minimum(:occurred_at)
end
