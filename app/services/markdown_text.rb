# frozen_string_literal: true

# `filter_html` drops raw tags during parsing (no separate sanitize pass
# needed). `no_images` because devlogs use an upload field instead — a remote
# image is a tracking request to a URL the writer chose. `hard_wrap` since
# this is written in a plain textarea and line breaks should round-trip.
class MarkdownText
  OPTIONS = {
    filter_html: true,
    no_images: true,
    no_styles: true,
    safe_links_only: true,
    hard_wrap: true,
    link_attributes: { rel: "nofollow noopener", target: "_blank" }
  }.freeze

  EXTENSIONS = {
    autolink: true,
    fenced_code_blocks: true,
    strikethrough: true,
    tables: true,
    no_intra_emphasis: true,
    lax_spacing: true
  }.freeze

  # Memoized: Redcarpet::Markdown is reusable, and a review page can render
  # dozens of devlogs at once.
  def self.parser
    @parser ||= Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(**OPTIONS), **EXTENSIONS)
  end

  def self.render(text)
    return "".html_safe if text.blank?

    parser.render(text.to_s).html_safe
  end
end
