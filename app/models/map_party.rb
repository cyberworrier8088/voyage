# frozen_string_literal: true

module MapParty
  TONES = %w[gold sky grape pink green red].freeze
  EMOTES = %w[👋 🎉 🔥 ❤️ 😂].freeze

  def self.tone_for(user) = TONES[user.id % TONES.size]
end
