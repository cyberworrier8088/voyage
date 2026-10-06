# frozen_string_literal: true

# Creates or updates docs from uploaded markdown files with YAML frontmatter, matched by slug.
# Every file is checked first; one bad file imports nothing.
class DocImport
  include ActiveModel::Model

  MAX_FILES = 50
  MAX_BYTES = 1.megabyte
  FIELDS = %w[title heading slug audience position public_access published].freeze
  FRONTMATTER = /\A---[ \t]*\n(.*?)\n---[ \t]*(?:\n|\z)(.*)\z/m
  AUDITED = %w[title slug heading audience public_access published].freeze

  Entry = Data.define(:filename, :doc)

  attr_reader :created, :updated, :unchanged

  def initialize(files:, actor:)
    @files = Array(files).compact_blank
    @actor = actor
    @created = @updated = @unchanged = 0
  end

  def run
    return false unless (entries = prepare)

    Doc.transaction { entries.each { |entry| save(entry.doc) } }
    true
  end

  def summary = "#{created} created, #{updated} updated, #{unchanged} unchanged."

  private

  attr_reader :files, :actor

  def prepare
    errors.add(:base, "Choose at least one markdown file.") if files.empty?
    errors.add(:base, "Import at most #{MAX_FILES} files at a time.") if files.size > MAX_FILES
    return if errors.any?

    entries = files.filter_map { |file| build(file) }
    flag_duplicate_slugs(entries)
    entries if errors.empty?
  end

  def build(file)
    name = file.original_filename.to_s
    return reject(name, "isn't a .md file") unless name.end_with?(".md")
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
    doc.assign_attributes(fields.merge("body" => body, "published" => published))
    return reject(name, doc.errors.full_messages.to_sentence) unless doc.valid?

    Entry.new(filename: name, doc: doc)
  end

  def flag_duplicate_slugs(entries)
    entries.group_by { |entry| entry.doc.slug }.each do |slug, same|
      next if same.one?

      errors.add(:base, "#{same.map(&:filename).to_sentence} all use the slug #{slug}")
    end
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
