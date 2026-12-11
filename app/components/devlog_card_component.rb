# frozen_string_literal: true

# Never the review verdict: that belongs to the owner's and reviewers' pages.
class DevlogCardComponent < Ui::BaseComponent
  CLIP_AFTER = 320

  def initialize(devlog:, viewer:, activity:, project_page:, open_comments: false, clip: false, meta: true,
                 links_for: nil)
    @devlog = devlog
    @viewer = viewer
    @activity = activity
    @project_page = project_page
    @open_comments = open_comments
    @clip = clip
    @meta = meta
    @links_for = links_for
  end

  private

  attr_reader :devlog, :viewer, :activity, :project_page, :open_comments, :links_for

  def meta? = @meta

  def hours = helpers.number_with_precision(devlog.covered_hours, precision: 1, strip_insignificant_zeros: true)

  def body_html = MarkdownText.render(Mentions.link(devlog.body, activity.mentioned(devlog)))

  def clipped? = @clip && devlog.body.length > CLIP_AFTER

  def posted_at = devlog.created_at.strftime("%-d %B %Y at %H:%M")

  def devlog_anchor = helpers.devlog_link_path(devlog)

  def media_entries = @media_entries ||= devlog.viewable_media + devlog.viewable_timelapses

  def media_count = media_entries.size

  def media_pages = @media_pages ||= media_entries.each_slice(4).to_a

  def media_paged? = media_pages.many?
end
