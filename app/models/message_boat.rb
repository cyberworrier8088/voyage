# frozen_string_literal: true

# A short message a member floats on the map for a few days. Boats are bought with silver shells into
# users.message_boats_owned, and a launch uses one. The body is never edited after launch, and likes
# change neither where nor how long a boat is shown.
class MessageBoat < ApplicationRecord
  PRICE = 60
  # The most unlaunched boats a member can hold, so shells can't be turned into a stockpile.
  MAX_OWNED = 10
  LIFETIME = 5.days
  COOLDOWN = 24.hours
  MAX_LENGTH = 280
  AREA_CAPACITY = 60
  ROTATE_EVERY = 20.seconds
  # Matched as whole words, so "class" and "pass" get through.
  BLOCKED_WORDS = (Usernames::PROFANITY - %w[trump epstein]).freeze
  BLOCKED = /(?<![[:alnum:]])(?:#{BLOCKED_WORDS.map { Regexp.escape(it) }.join("|")})(?![[:alnum:]])/i

  Refused = Class.new(StandardError)

  belongs_to :user
  belongs_to :removed_by, class_name: "User", optional: true
  has_many :likes, class_name: "MessageBoatLike", dependent: :delete_all
  has_many :reports, class_name: "MessageBoatReport", dependent: :delete_all

  normalizes :body, with: ->(body) { StyledText.plain(body).gsub(/\p{Cf}/, "").gsub(/[\p{Cc}\p{Zl}\p{Zp}]+/, " ").squish }

  validates :area, inclusion: { in: ->(_) { WorldMap::BOAT_AREAS.keys }, message: "isn't on the map." }
  validate :body_is_allowed, on: :create

  scope :afloat, ->(at = Time.current) { where(removed_at: nil).where(expires_at: at..) }
  # Hidden everywhere once the author is suspended or banned, without removing the row.
  scope :shown, -> { afloat.joins(:user).merge(User.publicly_visible) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # Charges the shells and adds the boats, or raises Refused with the reason.
  def self.buy!(user:, quantity:)
    unless quantity.is_a?(Integer) && quantity.between?(1, MAX_OWNED)
      raise Refused, "Pick a whole number from 1 to #{MAX_OWNED}."
    end

    cost = quantity * PRICE
    transaction do
      user.lock!
      unless user.can_earn? && User.publicly_visible.exists?(id: user.id)
        raise Refused, "Your account can't buy boats right now."
      end
      if user.message_boats_owned + quantity > MAX_OWNED
        raise Refused, "You can only hold #{MAX_OWNED} unlaunched boats at once. You have #{user.message_boats_owned} now."
      end
      raise Refused, "You don't have enough silver shells. It costs #{cost}." if user.shells < cost

      ShellEntry.spend!(user: user, amount: cost)
      user.increment!(:message_boats_owned, quantity)
    end
  end

  # Uses one owned boat and launches it, or raises Refused with the reason. The user row lock stops
  # one boat being used twice; the area lock stops two members taking an area's last place.
  def self.launch!(user:, body:, area:)
    boat = new(user: user, body: body, area: area.to_s)
    transaction do
      user.lock!
      unless user.can_earn? && User.publicly_visible.exists?(id: user.id)
        raise Refused, "Only members who can earn rewards can launch a boat."
      end
      raise Refused, "You already have a boat on the water." if user.message_boats.afloat.exists?
      raise Refused, "You can launch one boat every 24 hours." if user.message_boats.exists?(created_at: COOLDOWN.ago..)
      raise Refused, "You don't have a message boat to launch." if user.message_boats_owned < 1
      raise Refused, boat.errors.full_messages.to_sentence unless boat.valid?

      connection.execute("SELECT pg_advisory_xact_lock(#{connection.quote(area_lock_key(boat.area))})")
      raise Refused, "That area is full. Pick another one." if full?(boat.area)

      boat.expires_at = LIFETIME.from_now
      boat.save!
      user.decrement!(:message_boats_owned)
    end
    boat
  end

  def self.full?(area) = afloat.where(area: area).count >= AREA_CAPACITY

  def self.full_areas = afloat.group(:area).count.select { |_, count| count >= AREA_CAPACITY }.keys

  # When the member may launch again, or nil if the wait is over.
  def self.next_launch_at(user)
    last = user.message_boats.maximum(:created_at)
    last + COOLDOWN if last && last > COOLDOWN.ago
  end

  def self.area_lock_key(area) = Zlib.crc32("message_boats/#{area}")

  # Every boat on the water, oldest first in each area. message_boats_controller.js draws a window of
  # them that moves on the clock when an area has more boats than places.
  def self.by_area = shown.includes(:user).order(:id).group_by(&:area)

  def afloat?(at = Time.current) = removed_at.nil? && expires_at >= at

  def removable_by?(someone) = someone.present? && (someone == user || someone.can_review?)

  def remove!(by:)
    update!(removed_at: Time.current, removed_by: by) if removed_at.nil?
  end

  private

  def body_is_allowed
    if body.blank?
      errors.add(:base, "Message is empty.")
    elsif body.length > MAX_LENGTH
      errors.add(:base, "Message is longer than #{MAX_LENGTH} characters.")
    elsif body.match?(BLOCKED)
      errors.add(:base, "Message has a word that isn't allowed.")
    end
  end
end
