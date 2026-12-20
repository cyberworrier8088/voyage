# frozen_string_literal: true

class Doc < ApplicationRecord
  # Who a doc is written for. Admins read every audience; everyone else reads the audiences their role earns.
  enum :audience, { everyone: 0, reviewers: 1, fulfillers: 2, admins: 3 }, validate: true, default: :everyone

  AUDIENCE_LABELS = {
    "everyone" => "Everyone",
    "reviewers" => "Reviewers",
    "fulfillers" => "Fulfillers",
    "admins" => "Admins"
  }.freeze

  SLUG_FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  START_HEADING = "Getting started"

  belongs_to :updated_by, class_name: "User", optional: true

  normalizes :help_topic, :help_summary, :help_detail, with: ->(value) { value.strip.presence }

  before_validation :normalize_slug_and_cover

  validates :title, presence: true, length: { maximum: 120 }
  validates :heading, presence: true, length: { maximum: 80 }
  validates :slug, presence: true, uniqueness: true, length: { maximum: 120 },
                   format: { with: SLUG_FORMAT, message: "can only have lowercase letters, numbers and dashes" }
  validates :body, presence: true
  validates :cover, length: { maximum: 255 }
  validates :position, numericality: { only_integer: true }
  validates :help_topic, inclusion: { in: HelpTopic::TOPICS.keys }, uniqueness: true, allow_nil: true
  validates :help_summary, length: { maximum: 160 }
  validates :help_detail, length: { maximum: 500 }
  validate :public_docs_are_for_everyone

  scope :published, -> { where(published: true) }
  scope :in_order, -> { order(:heading, :position, :title) }

  # A signed-out visitor reads only public docs; admins also read drafts so they can proof them in place.
  def self.visible_to(user)
    return in_order.published.where(public_access: true, audience: :everyone) if user.nil?
    return in_order if user.admin?

    audiences = [ :everyone ]
    audiences << :reviewers if user.can_review?
    audiences << :fulfillers if user.can_fulfil?
    in_order.published.where(audience: audiences)
  end

  def self.headings = distinct.order(:heading).pluck(:heading)

  def self.next_position(heading) = where(heading: heading).maximum(:position).to_i + 1

  def to_param = slug

  # Renumbers the whole heading, because docs that share a position sort by title and a swap would not move them.
  def move(offset)
    transaction do
      docs = Doc.where(heading: heading).in_order.lock.to_a
      from = docs.index(self)
      to = from + offset
      next unless to.between?(0, docs.size - 1)

      docs.insert(to, docs.delete_at(from))
      docs.each.with_index(1) { |doc, position| doc.update_columns(position: position) unless doc.position == position }
    end
  end

  def audience_label = AUDIENCE_LABELS.fetch(audience)

  def draft? = !published?

  EXCERPT_LENGTH = 160

  # The first paragraph that isn't a heading or an image, so the index card says what the doc is about.
  def excerpt
    line = body.to_s.lines.map(&:strip).find { |l| l.present? && !l.start_with?("#", "!") }
    line.to_s.gsub(/[*_`>#\[\]]/, "").truncate(EXCERPT_LENGTH)
  end

  def cover_image
    return if cover.blank?

    @cover_image ||= DocImage.find_by(name: DocImage.key(cover))
  end

  private

  def normalize_slug_and_cover
    self.slug = slug.presence&.strip&.downcase || title.to_s.parameterize.truncate(120, omission: "")
    self.cover = cover.presence && DocImage.key(cover)
  end

  def public_docs_are_for_everyone
    return unless public_access? && !everyone?

    errors.add(:public_access, "can only be set on a doc for everyone")
  end
end
