# frozen_string_literal: true

# Creates or updates docs from uploaded markdown files with YAML frontmatter, matched by slug, and
# stores uploaded images by filename so bodies can embed them. Other files in a folder are skipped.
# Every file is checked first; one bad file imports nothing.
class DocImport
  include ActiveModel::Model

  MAX_FILES = 300
  MAX_BYTES = 1.megabyte
  MODES = %w[merge replace].freeze
  FIELDS = %w[title heading slug audience position public_access published cover].freeze
  FRONTMATTER = /\A---[ \t]*\n(.*?)\n---[ \t]*(?:\n|\z)(.*)\z/m
  LEADING_IMAGE = /\A(?:#{DocImage::EMBED}|#{DocImage::LINK})[ \t]*\n*/
  AUDITED = %w[title slug heading audience public_access published].freeze

  Entry = Data.define(:filename, :doc)

  attr_reader :mode, :created, :updated, :unchanged, :deleted, :images, :skipped

  def initialize(files:, actor:, mode: "merge")
    @files = Array(files).compact_blank
    @actor = actor
    @mode = MODES.include?(mode.to_s) ? mode.to_s : "merge"
    @created = @updated = @unchanged = @deleted = @images = 0
    @skipped = []
  end

  def replace? = mode == "replace"

  def run
    return false unless (prepared = prepare)

    entries, images = prepared
    Doc.transaction do
      delete_missing(entries, images) if replace?
      images.each(&:save!)
      entries.each { |entry| save(entry.doc) }
    end
    @images = images.size
    true
  end

  def summary
    parts = [ "#{created} created", "#{updated} updated", "#{unchanged} unchanged" ]
    parts << "#{deleted} deleted" if replace?
    parts << "#{images} #{'image'.pluralize(images)}" if images.positive?
    parts << "#{skipped.size} other #{'file'.pluralize(skipped.size)} skipped" if skipped.any?
    "#{parts.join(', ')}."
  end

  private

  attr_reader :files, :actor

  def prepare
    errors.add(:base, "Choose at least one markdown file.") if files.empty?
    errors.add(:base, "Import at most #{MAX_FILES} files at a time.") if files.size > MAX_FILES
    return if errors.any?

    markdown, pictures, others = files.group_by { |file| kind(file) }.values_at(:markdown, :image, :other).map { |list| list || [] }
    @skipped = others.map { |file| file.original_filename.to_s }
    images = pictures.filter_map { |file| build_image(file) }
    entries = markdown.filter_map { |file| build(file) }
    errors.add(:base, "Choose at least one markdown file.") if markdown.empty?
    flag_duplicates(entries, images)
    flag_missing_images(entries, images)
    [ entries, images ] if errors.empty?
  end

  def kind(file)
    name = file.original_filename.to_s
    return :markdown if name.downcase.end_with?(".md")

    DocImage.image_name?(name) ? :image : :other
  end

  def build(file)
    name = file.original_filename.to_s
    return reject(name, "is over #{MAX_BYTES / 1.megabyte} MB") if file.size > MAX_BYTES

    text = file.read.force_encoding(Encoding::UTF_8)
    return reject(name, "isn't valid UTF-8") unless text.valid_encoding?

    match = text.delete_prefix("﻿").gsub("\r\n", "\n").match(FRONTMATTER)
    return reject(name, "has no frontmatter between --- lines") unless match

    fields = YAML.safe_load(match[1])
    return reject(name, "has frontmatter that isn't a list of fields") unless fields.is_a?(Hash)

    unknown = fields.keys.map(&:to_s) - FIELDS
    return reject(name, "has unknown #{'field'.pluralize(unknown.size)}: #{unknown.join(', ')}") if unknown.any?

    assign(name, fields, match[2].strip)
  rescue Psych::Exception => e
    reject(name, "has frontmatter that isn't valid YAML (#{e.message.lines.first.strip})")
  end

  def assign(name, fields, body)
    slug = fields["slug"].presence&.to_s || fields["title"].to_s.parameterize.truncate(120, omission: "")
    doc = Doc.find_or_initialize_by(slug: slug.strip.downcase)
    published = fields.fetch("published") { doc.new_record? || doc.published? }
    cover = fields["cover"].presence
    if cover.nil? && (match = body.match(LEADING_IMAGE)) && match.post_match.present?
      cover = DocImage.key(match[1] || match[4])
      body = match.post_match if cover
    end
    doc.assign_attributes(fields.merge("body" => body, "published" => published, "cover" => cover))
    return reject(name, doc.errors.full_messages.to_sentence) unless doc.valid?

    Entry.new(filename: name, doc: doc)
  end

  def build_image(file)
    name = file.original_filename.to_s
    image = DocImage.find_or_initialize_by(name: DocImage.key(name))
    image.file = { io: file, filename: name }
    return reject(name, image.errors.full_messages.to_sentence) unless image.valid?

    image
  end

  def flag_duplicates(entries, images)
    entries.group_by { |entry| entry.doc.slug }.each do |slug, same|
      errors.add(:base, "#{same.map(&:filename).to_sentence} all use the slug #{slug}") unless same.one?
    end
    images.group_by(&:name).each do |name, same|
      errors.add(:base, "#{same.size} files are named #{name}; image names must be unique") unless same.one?
    end
  end

  # A body may embed an image from this upload or, when merging, one already stored.
  def flag_missing_images(entries, images)
    known = images.map(&:name)
    entries.each do |entry|
      wanted = (DocImage.referenced_keys(entry.doc.body) + [ entry.doc.cover ]).compact.uniq - known
      wanted -= DocImage.where(name: wanted).pluck(:name) if wanted.any? && !replace?
      next if wanted.empty?

      errors.add(:base, "#{entry.filename} embeds #{'an image' if wanted.one?}#{'images' unless wanted.one?} not in the upload: #{wanted.join(', ')}")
    end
  end

  def delete_missing(entries, images)
    Doc.where.not(slug: entries.map { |entry| entry.doc.slug }).find_each do |doc|
      doc.destroy!
      AdminAction.record(actor: actor, target: actor, action: "doc.destroyed",
                         changes: { "title" => { "from" => doc.title, "to" => nil } })
      @deleted += 1
    end
    DocImage.where.not(name: images.map(&:name)).find_each(&:destroy!)
  end

  def save(doc)
    unless doc.new_record? || doc.changed?
      @unchanged += 1
      return
    end

    action = doc.new_record? ? "doc.created" : "doc.updated"
    doc.update!(updated_by: actor)
    AdminAction.record(actor: actor, target: doc, action: action, changes: AdminAction.diff(doc, AUDITED))
    action == "doc.created" ? @created += 1 : @updated += 1
  end

  def reject(name, message)
    errors.add(:base, "#{name} #{message}")
    nil
  end
end
