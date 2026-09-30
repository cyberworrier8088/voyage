# frozen_string_literal: true

# Never the review verdict: that belongs to the owner's and reviewers' pages.
class DevlogCardComponent < Ui::BaseComponent
  CLIP_AFTER = 320

  def initialize(devlog:, viewer:, activity:, project_page:, open_comments: false, clip: false)
    @devlog = devlog
    @viewer = viewer
    @activity = activity
    @project_page = project_page
    @open_comments = open_comments
    @clip = clip
  end

  private

  attr_reader :devlog, :viewer, :activity, :project_page, :open_comments

  def liked? = activity.liked?(devlog)

  def like_count = activity.like_count(devlog)

  def comment_count = activity.comment_count(devlog)

  def comments = activity.comments(devlog)

  def can_like? = viewer.present? && viewer.id != devlog.user_id

  def body_html = MarkdownText.render(Mentions.link(devlog.body, activity.mentioned(devlog)))

  # A long write-up or an attachment gets folded in the feed so the card stays a card.
  def clipped? = @clip && (devlog.body.length > CLIP_AFTER || devlog.media_viewable?)

  def posted_at = devlog.created_at.strftime("%-d %B %Y at %H:%M")

  def like_label
    tally = like_count.positive? ? " · #{like_count}" : ""
    (liked? ? "Liked" : "Like") + tally
  end

  def devlog_anchor = "#{project_page}##{helpers.dom_id(devlog)}"
end
