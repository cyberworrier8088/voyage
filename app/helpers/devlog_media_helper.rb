# frozen_string_literal: true

module DevlogMediaHelper
  def devlog_media_track_attributes(paged)
    return {} unless paged

    { class: "devlog-media-pages", tabindex: 0, aria: { label: "Attachments" },
      data: { media_pages_target: "track", action: "scroll->media-pages#sync" } }
  end
end
