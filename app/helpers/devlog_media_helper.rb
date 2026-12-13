# frozen_string_literal: true

module DevlogMediaHelper
  def devlog_media_track_attributes(paged)
    return {} unless paged

    { class: "devlog-media-pages", tabindex: 0, aria: { label: "Attachments" },
      data: { media_pages_target: "track", action: "scroll->media-pages#sync pointerdown->media-pages#press pointermove->media-pages#move " \
                                           "pointerup->media-pages#release pointercancel->media-pages#release " \
                                           "dragstart->media-pages#blockNativeDrag click->media-pages#swallow:capture" } }
  end
end
