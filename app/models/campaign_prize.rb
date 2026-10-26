# frozen_string_literal: true

# A step's prize column: "avatar_part:<layer>/<name>" or "profile_frame:<key>".
CampaignPrize = Data.define(:kind, :key, :name) do
  def self.parse(value)
    kind, key = value.to_s.split(":", 2)
    return nil if key.blank?

    case kind
    when "avatar_part"
      layer, name = key.split("/", 2)
      return nil unless Avatar.locked?(layer, name)

      new(kind: "avatar_part", key: key, name: "#{Avatar::LABELS.fetch(layer)} #{name}")
    when "profile_frame"
      frame = ProfileFrames.find(key)
      frame && new(kind: "profile_frame", key: key, name: "#{frame.name} frame")
    end
  end

  def self.all
    parts = Avatar::LOCKED.flat_map do |layer, names|
      names.map { |name| parse("avatar_part:#{layer}/#{name}") }
    end
    frames = ProfileFrames::CATALOGUE.map { |frame| parse("profile_frame:#{frame.key}") }
    parts + frames
  end

  def avatar_part? = kind == "avatar_part"

  def profile_frame? = kind == "profile_frame"

  def to_s = "#{kind}:#{key}"

  def thumb_path
    return nil unless avatar_part?

    Avatar.thumb_path(*key.split("/", 2))
  end
end
