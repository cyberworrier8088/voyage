# frozen_string_literal: true

# The body, link and attachments of a devlog, shared by the posted card and the draft preview.
# The block renders between the text and the attachments.
class DevlogContentComponent < Ui::BaseComponent
  def initialize(body_html:, link:, media:, media_url:)
    @body_html = body_html
    @link = link
    @media = media
    @media_url = media_url
  end

  private

  attr_reader :body_html, :link, :media

  def media_url(item) = @media_url.call(item)

  def media_pages = @media_pages ||= media.each_slice(4).to_a

  def media_paged? = media_pages.many?
end
