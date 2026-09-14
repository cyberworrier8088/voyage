# frozen_string_literal: true

# `no_images`: devlogs use an upload field instead, since a remote image is a tracking request to
# a URL the writer chose.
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

  def self.parser
    @parser ||= Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(**OPTIONS), **EXTENSIONS)
  end

  def self.render(text)
    return "".html_safe if text.blank?

    parser.render(text.to_s).html_safe
  end
end
