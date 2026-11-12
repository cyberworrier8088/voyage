# frozen_string_literal: true

module Notice
  # `key` is stored in users.muted_notices, so renaming one needs a migration.
  Category = Data.define(:key, :name, :optional) do
    def initialize(key:, name:, optional: false) = super
  end

  CATALOGUE = [
    Category.new(key: "welcome", name: "Welcome"),
    Category.new(key: "verdict", name: "Reviews"),
    Category.new(key: "devlog", name: "Devlogs", optional: true),
    Category.new(key: "standing", name: "Badges and ranks", optional: true),
    Category.new(key: "grant", name: "Admin grants"),
    Category.new(key: "streak", name: "Streaks", optional: true),
    Category.new(key: "shop", name: "Shop orders"),
    Category.new(key: "campaign", name: "Campaigns"),
    Category.new(key: "reviewer", name: "Reviewer messages"),
    Category.new(key: "staff", name: "Messages from staff"),
    Category.new(key: "mention", name: "Mentions"),
    Category.new(key: "circuit", name: "Circuits", optional: true),
    Category.new(key: "reminder", name: "Reminders", optional: true)
  ].freeze

  KEYS = CATALOGUE.map(&:key).freeze
  OPTIONAL = CATALOGUE.select(&:optional).freeze
  OPTIONAL_KEYS = OPTIONAL.map(&:key).freeze
  BY_KEY = CATALOGUE.index_by(&:key).freeze

  def self.find(key) = BY_KEY[key.to_s]

  # Checked before enqueueing, not inside the job, so a muted notice never even reaches the queue.
  def self.wanted?(user, category)
    return false if user.blank?
    return false unless user.slack_dms?
    return false if user.muted_notices.include?(category.to_s)

    KEYS.include?(category.to_s)
  end

  # Renders app/views/notices/<template>.slack_message.slocks with `locals`, then the shared footer linking to `path`.
  def self.deliver(user:, category:, template:, path:, link_label: nil, **locals)
    return false unless wanted?(user, category)
    raise ArgumentError, "a notice needs a link back" if path.blank?

    blocks = Slack::Blocks.render("notices/#{template}", user: user, **locals) +
             Slack::Blocks.render("notices/footer", path: path, category: find(category),
                                                    link_label: link_label || "Open it in #{Keep::NAME}")
    SlackDmJob.perform_later(user_id: user.id, category: category.to_s,
                             text: Slack::Blocks.fallback(blocks), blocks: blocks)
    true
  end
end
