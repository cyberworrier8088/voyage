# frozen_string_literal: true

class CommentsComponent < Ui::BaseComponent
  def initialize(comments:, form_url:, remove_path:, field_id:, viewer:, mentioned: ->(_) { [] },
                 total: nil, more_href: nil, compact: false)
    @comments = comments
    @form_url = form_url
    @remove_path = remove_path
    @field_id = field_id
    @viewer = viewer
    @mentioned = mentioned
    @total = total
    @more_href = more_href
    @compact = compact
  end

  private

  attr_reader :comments, :form_url, :remove_path, :field_id, :viewer, :more_href, :compact

  def can_write? = viewer.present? && viewer.onboarded?

  def total = @total || comments.size

  def hidden_count = [ total - comments.size, 0 ].max

  def body_html(comment) = MarkdownText.render(Mentions.link(comment.body, @mentioned.call(comment)))
end
