# frozen_string_literal: true

# What the bot is allowed to DM about, and whether this participant wants it.
#
# One list, in one file, because three things have to agree on it: the senders
# in `Notices`, `User#keep_notices!`, and the column that stores
# the opt-outs. A category that exists in a sender and not in the panel is a
# message nobody can turn off.
module Notice
  # `key` is stored in `users.muted_notices`, so renaming one is a migration.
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
      hint: "When an order of yours is placed."
    )
  ].freeze

  KEYS = CATALOGUE.map(&:key).freeze
  BY_KEY = CATALOGUE.index_by(&:key).freeze

  def self.find(key) = BY_KEY[key.to_s]

  # Every gate, in the order they can fail, checked before anything is
  # enqueued. A muted category must not reach the queue at all: a job that
  # exists and then decides not to send is a job somebody has to read the
  # source of to understand.
  def self.wanted?(user, category)
    return false if user.blank?
    return false unless user.slack_dms?
    return false if user.muted_notices.include?(category.to_s)

    KEYS.include?(category.to_s)
  end

  # The one way a DM is sent.
  #
  # `path` is a path and never a URL: the absolute host is the job's business,
  # so a caller cannot accidentally deep-link to localhost from a console.
  # There is always a path. A notification about something, that does not link
  # to the thing, makes somebody go and find it.
  def self.deliver(user:, category:, text:, path:)
    return false unless wanted?(user, category)
    raise ArgumentError, "a notice needs a link back" if path.blank?

    SlackDmJob.perform_later(user_id: user.id, category: category.to_s, text: text, path: path)
    true
  end
end
