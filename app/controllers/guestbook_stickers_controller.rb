# frozen_string_literal: true

class GuestbookStickersController < ApplicationController
  throttle to: 30, within: 1.minute, with: -> { head :too_many_requests }

  before_action :set_page

  def create
    sticker = @page.guestbook_stickers.new(placer: current_user, kind: params[:kind].to_s, **placement)

    unless sticker.save
      return redirect_to profile_path(@page.username, anchor: "guestbook"),
                         alert: sticker.errors.full_messages.to_sentence
    end

    Notification.batch!(user: @page, actor: current_user, kind: :comment, subject: @page,
                        path: profile_path(@page.username, anchor: "guestbook")) do |others|
      "#{Notification.with_others(current_user.display_name, others)} put stickers in your guestbook."
    end
    redirect_to profile_path(@page.username, anchor: "guestbook")
  rescue ActiveRecord::RecordNotUnique
    redirect_to profile_path(@page.username, anchor: "guestbook"), alert: "That sticker is already on this page."
  end

  def update
    sticker = @page.guestbook_stickers.find(params[:id])
    # 404 rather than 403: a sticker somebody else placed is none of this user's business.
    raise ActionController::RoutingError, "Not Found" unless sticker.movable_by?(current_user)

    sticker.update!(**placement)
    head :no_content
  end

  private

  def set_page
    @page = User.find_by(username: Usernames.normalize(params[:username]))
    raise ActionController::RoutingError, "Not Found" unless @page&.profile_visible?
  end

  def placement
    { x: GuestbookSticker.clamp(params[:x]), y: GuestbookSticker.clamp(params[:y]),
      rotation: GuestbookSticker.clamp_rotation(params[:rotation]) }
  end
end
