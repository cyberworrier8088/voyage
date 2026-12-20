# frozen_string_literal: true

module MessageBoatsHelper
  # What message_boats_controller.js draws and shows: each area's boats, oldest first.
  def message_boats_payload(by_area)
    boats = by_area.values.flatten
    liked = current_user.message_boat_likes.where(message_boat_id: boats.map(&:id)).pluck(:message_boat_id).to_set
    reported = current_user.message_boat_reports.where(message_boat_id: boats.map(&:id)).pluck(:message_boat_id).to_set
    by_area.transform_values do |list|
      list.map do |boat|
        { id: boat.id, body: boat.body, author: "@#{boat.user.username}", profile: profile_path(boat.user.username),
          url: message_boat_path(boat), likes: boat.likes_count, liked: liked.include?(boat.id), reported: reported.include?(boat.id),
          mine: boat.user_id == current_user.id, removable: boat.removable_by?(current_user),
          posted: message_boat_posted(boat) }
      end
    end
  end

  def message_boat_posted(boat)
    days = ((boat.expires_at - Time.current) / 1.day).ceil.clamp(1..)
    "Posted #{short_date(boat.created_at)} (#{pluralize(days, 'day')} remaining)"
  end

  def message_boat_places = WorldMap::BOAT_AREAS.transform_values { it[:places] }
end
