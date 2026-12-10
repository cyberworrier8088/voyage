# frozen_string_literal: true

# A copy of a Lapse timelapse shown on a devlog. RefreshDevlogTimelapsesJob keeps it in step with Lapse,
# so edits made there show up here.
class DevlogTimelapse < ApplicationRecord
  belongs_to :devlog

  validates :lapse_id, presence: true, uniqueness: { message: "is already on another devlog" }
  validates :hackatime_project, presence: true

  scope :in_order, -> { order(:recorded_at, :id) }

  def self.attributes_from(timelapse)
    { lapse_id: timelapse.id, name: timelapse.name, hackatime_project: timelapse.hackatime_project,
      playback_url: timelapse.playback_url, thumbnail_url: timelapse.thumbnail_url,
      duration: timelapse.duration, recorded_at: timelapse.created_at,
      checked_at: Time.current, unavailable_at: nil }
  end

  def refresh!(client = Lapse::Client.new)
    timelapse = client.timelapse(lapse_id)
    if timelapse.public?
      update!(self.class.attributes_from(timelapse).except(:lapse_id, :hackatime_project))
    else
      update!(checked_at: Time.current, unavailable_at: unavailable_at || Time.current)
    end
  rescue Lapse::Client::Error => e
    raise unless e.not_found?

    update!(checked_at: Time.current, unavailable_at: unavailable_at || Time.current)
  end

  def available? = unavailable_at.nil? && playback_url.present?

  def url = Lapse::Client::Timelapse.url_for(lapse_id)

  def title = name.presence || "Untitled timelapse"

  def self.duration_label(seconds)
    seconds = seconds.to_i
    return "#{seconds}s" if seconds < 60

    hours, minutes = (seconds / 60).divmod(60)
    hours.positive? ? "#{hours}h #{minutes}m" : "#{minutes}m"
  end
end
