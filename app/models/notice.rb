# frozen_string_literal: true

module Notice
  # `key` is stored in users.muted_notices, so renaming one needs a migration.
  Category = Data.define(:key, :name, :hint)

  CATALOGUE = [
    Category.new(
      key: "welcome", name: "Welcome",
      hint: "Once, when you arrive."
    ),
    Category.new(
      key: "verdict", name: "Reviews",
      hint: "When a submission is approved or rejected."
    ),
    Category.new(
      key: "devlog", name: "Devlogs",
      hint: "When a devlog is counted, or is not."
    ),
    Category.new(
      key: "standing", name: "Badges and ranks",
      hint: "When you earn a badge or cross a rank."
    ),
    Category.new(
      key: "grant", name: "Admin grants",
      hint: "When someone hands you coins, and why."
    ),
    Category.new(
      key: "streak", name: "Streaks",
      hint: "When a streak is about to end, and when it has."
    ),
    Category.new(
      key: "shop", name: "Shop orders",
      hint: "When an order of yours is placed, fulfilled, or refunded."
    ),
    Category.new(
      key: "campaign", name: "Campaigns",
      hint: "When you clear a campaign step, and when you beat one."
    ),
    Category.new(
      key: "reviewer", name: "Reviewer messages",
      hint: "When an admin returns a review to you, or writes to you about one."
    ),
    Category.new(
      key: "mention", name: "Mentions",
      hint: "When someone mentions you in a devlog or a comment."
    ),
    Category.new(
      key: "circuit", name: "Circuits",
      hint: "When you're invited to a circuit, your week turns gold, or the circuit gets paid."
    )
  ].freeze

  KEYS = CATALOGUE.map(&:key).freeze
  BY_KEY = CATALOGUE.index_by(&:key).freeze

  def self.find(key) = BY_KEY[key.to_s]

  # Checked before enqueueing, not inside the job, so a muted notice never even reaches the queue.
  def self.wanted?(user, category)
    return false if user.blank?
    return false unless user.slack_dms?
    return false if user.muted_notices.include?(category.to_s)

    KEYS.include?(category.to_s)
  end

  # `path`, never a full URL: the host is resolved in the job, so a console caller can't accidentally bake in localhost.
  # `fields` is label => value, shown side by side under the text.
  def self.deliver(user:, category:, text:, path:, title: nil, fields: {}, link_label: nil)
    return false unless wanted?(user, category)
    raise ArgumentError, "a notice needs a link back" if path.blank?

    extras = { title: title, fields: fields.transform_keys(&:to_s), link_label: link_label }.compact_blank
    SlackDmJob.perform_later(user_id: user.id, category: category.to_s, text: text, path: path, **extras)
    true
  end
end
