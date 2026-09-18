# frozen_string_literal: true

module Mentioning
  extend ActiveSupport::Concern

  included do
    acts_as_mentioner
    after_create_commit -> { Mentions.record!(self, text: body, author: mention_author) }
  end

  def mentioned_users = Mention.mentioned_by(self).includes(:mentionable).map(&:mentionable)
end
