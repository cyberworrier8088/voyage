# frozen_string_literal: true

# The small subset of markdown a devlog is written in.
#
# Filtered rather than sanitised: `filter_html` makes Redcarpet drop raw tags
# while it parses, so nothing anybody types can arrive at a reviewer as markup,
# and there is no second pass to get wrong. Images are off for the same reason
# a devlog has an upload field instead: a remote image is a request the reader's
# browser makes to somewhere the writer chose.
#
# `hard_wrap` because people write these in a textarea and expect their own line
# breaks back.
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

  # One renderer per process. Redcarpet's own README says a Markdown object is
  # reusable, and building one per devlog on a review page with thirty of them
  # is thirty parsers nobody needed.
  def self.parser
    @parser ||= Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(**OPTIONS), **EXTENSIONS)
  end

  def self.render(text)
    return "".html_safe if text.blank?

    parser.render(text.to_s).html_safe
  end
end
