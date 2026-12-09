# frozen_string_literal: true

# A step's prize column: "avatar_part:<layer>/<name>", "profile_frame:<key>" or "sticker:<key>".
CampaignPrize = Data.define(:kind, :key, :name) do
  def self.parse(value)
    kind, key = value.to_s.split(":", 2)
    return nil if key.blank?

    case kind
    when "avatar_part"
      layer, name = key.split("/", 2)
      return nil unless Avatar.locked?(layer, name)

      new(kind: "avatar_part", key: key, name: Avatar.label(layer, name))
    when "profile_frame"
      frame = ProfileFrames.find(key)
      frame && new(kind: "profile_frame", key: key, name: "#{frame.name} frame")
    when "sticker"
      sticker = Stickers.special.find { |entry| entry.key == key }
      sticker && new(kind: "sticker", key: key, name: "#{sticker.name} sticker")
    end
  end

  def self.all
    parts = Avatar::LOCKED.flat_map do |layer, names|
      names.map { |name| parse("avatar_part:#{layer}/#{name}") }
    end
    frames = ProfileFrames::CATALOGUE.map { |frame| parse("profile_frame:#{frame.key}") }
    stickers = Stickers.special.map { |entry| parse("sticker:#{entry.key}") }
    parts + frames + stickers
  end

  GROUPS = { "avatar_part" => "Avatar parts", "profile_frame" => "Profile frames", "sticker" => "Stickers" }.freeze

  def group = GROUPS.fetch(kind)

  def avatar_part? = kind == "avatar_part"

  def profile_frame? = kind == "profile_frame"

  def sticker? = kind == "sticker"

  def to_s = "#{kind}:#{key}"

  def thumb_path
    return nil unless avatar_part?

    Avatar.thumb_path(*key.split("/", 2))
  end

  ABOUT = {
    "avatar_part" => "An accessory you can put on your voyager avatar in the avatar maker.",
    "profile_frame" => "A ring that shows around your profile picture.",
    "sticker" => "A sticker you can place in guestbooks."
  }.freeze

  def about = ABOUT.fetch(kind)

  def tag
    case kind
    when "avatar_part" then "Avatar #{key.split('/', 2).first}"
    when "profile_frame" then "Profile frame"
    else "Sticker"
    end
  end

  # The default voyager wearing only this accessory, so the part is shown in place rather than as a bare mask.
  def avatar_parts
    return nil unless avatar_part?

    layer, name = key.split("/", 2)
    Avatar.normalize(Avatar::DEFAULT.merge(layer => [ name ]), unlocked: Avatar::ALL_UNLOCKED)
  end
end
