# frozen_string_literal: true

class GuestbookComponent < Ui::BaseComponent
  TILT_RANGE = -12..12

  def initialize(user:, stickers:, viewer:)
    @user = user
    @stickers = stickers
    @viewer = viewer
  end

  private

  attr_reader :user, :stickers, :viewer

  def can_place? = viewer.present? && viewer.onboarded?

  def owner? = viewer.present? && viewer == user

  def tray = @tray ||= Stickers.for(viewer)

  def used_kinds = @used_kinds ||= stickers.select { |sticker| sticker.placer_id == viewer&.id }.map(&:kind).to_set

  def art_url(sticker)
    sticker.kind == Stickers::AVATAR ? sticker.placer.portrait_url : sticker.entry.url
  end

  def art_name(sticker)
    sticker.kind == Stickers::AVATAR ? "#{sticker.placer.display_name}'s avatar" : sticker.entry.name
  end

  def tray_url(entry) = entry.key == Stickers::AVATAR ? viewer.portrait_url : entry.url

  def style(sticker)
    "--x: #{sticker.x.to_f}; --y: #{sticker.y.to_f}; --tilt: #{sticker.rotation}deg;"
  end

  def placed_at(sticker) = sticker.created_at.strftime("%-d %b %Y, %H:%M")

  def tip(sticker) = "#{sticker.placer.display_name} · #{placed_at(sticker)}"

  def sticker_data(sticker)
    data = { guestbook_target: "sticker" }
    if sticker.movable_by?(viewer)
      data.merge!(url: guestbook_sticker_path(sticker, username: user.username),
                  action: "pointerdown->guestbook#drag click->guestbook#cancelClickAfterDrag")
    end
    data
  end
end
