# frozen_string_literal: true

class GuestbookStickersController < ApplicationController
  throttle to: 30, within: 1.minute, name: "minute", by: -> { current_user.id }, with: -> { head :too_many_requests }
  throttle to: 200, within: 1.hour, name: "hour", by: -> { current_user.id }, with: -> { head :too_many_requests }

  before_action :set_page

  def create
    sticker = @page.guestbook_stickers.new(placer: current_user, kind: params[:kind].to_s, **placement)

    return back_to_page(alert: sticker.errors.full_messages.to_sentence) unless sticker.save

    Notification.batch!(user: @page, actor: current_user, kind: :comment, subject: @page,
                        path: profile_path(@page.username, anchor: "guestbook")) do |others|
      "#{Notification.with_others(current_user.display_name, others)} put stickers in your guestbook"
    end
    back_to_page
  rescue ActiveRecord::RecordNotUnique
    back_to_page(alert: "That sticker is already on this page.")
  end

  def update
    sticker = @page.guestbook_stickers.find(params[:id])
    # 404 rather than 403, so other people's stickers aren't confirmed to exist.
    raise ActionController::RoutingError, "Not Found" unless sticker.movable_by?(current_user)

    sticker.update!(**placement)
    head :no_content
  end

  def destroy
    sticker = @page.guestbook_stickers.find(params[:id])
    raise ActionController::RoutingError, "Not Found" unless sticker.removable_by?(current_user)

    sticker.destroy!
    back_to_page
  end

  private

  # Swaps only the guestbook: re-rendering the whole profile made a placed sticker take about a second to show.
  def back_to_page(alert: nil)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace("guestbook", GuestbookComponent.new(user: @page, stickers: @page.guestbook_stickers.on_page.to_a,
                                                                   viewer: current_user)),
          (turbo_stream.append_all("body", Ui::FlashComponent.new({ alert: alert })) if alert)
        ].compact
      end
      format.html { redirect_to profile_path(@page.username, anchor: "guestbook"), alert: alert }
    end
  end

  def set_page
    @page = User.find_by(username: Usernames.normalize(params[:username]))
    raise ActionController::RoutingError, "Not Found" unless @page&.profile_visible?
  end

  def placement
    { x: GuestbookSticker.clamp(params[:x]), y: GuestbookSticker.clamp(params[:y]),
      rotation: GuestbookSticker.clamp_rotation(params[:rotation]) }
  end
end
