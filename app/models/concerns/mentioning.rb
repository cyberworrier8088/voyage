# frozen_string_literal: true

module Mentioning
  extend ActiveSupport::Concern

  included do
    acts_as_mentioner
    after_create_commit -> { Mentions.record!(self, text: body, author: mention_author) }
    after_update_commit -> { Mentions.record!(self, text: body, author: mention_author) }, if: :saved_change_to_body?
  end

  def mentioned_users = Mention.mentioned_by(self).includes(:mentionable).map(&:mentionable)
end
