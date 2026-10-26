# frozen_string_literal: true

# Special stickers are the files under SPECIAL_ROOT, keyed by file name; a StickerGrant row gives a user one.
module Stickers
  AVATAR = "avatar"
  SPECIAL_ROOT = Rails.root.join("app/assets/images/landing/stickers")

  Entry = Data.define(:key, :name, :url, :file, :special)

  BASE = [
    Entry.new(key: AVATAR, name: "Your avatar", url: nil, file: nil, special: false),
    Entry.new(key: "yay", name: "Yay", url: "/emotes/yay.gif", file: Rails.public_path.join("emotes/yay.gif"), special: false),
    Entry.new(key: "heart", name: "Sparkling heart", url: "/emotes/tw_sparkling_heart.png",
              file: Rails.public_path.join("emotes/tw_sparkling_heart.png"), special: false)
  ].freeze

  def self.special
    @special ||= Dir.children(SPECIAL_ROOT).grep(/\.(png|webp)\z/).sort.map do |name|
      key = File.basename(name, ".*")
      Entry.new(key: key, name: key.tr("-", " ").capitalize, url: "landing/stickers/#{name}",
                file: SPECIAL_ROOT.join(name), special: true)
    end.freeze
  end

  def self.all = BASE + special

  def self.find(key) = all.find { |entry| entry.key == key.to_s }

  def self.special_keys = special.map(&:key)

  # Base stickers first, then the specials the user has been granted, in catalogue order.
  def self.for(user)
    held = user.sticker_grants.pluck(:key).to_set
    BASE + special.select { |entry| held.include?(entry.key) }
  end
end
