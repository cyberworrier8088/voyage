# frozen_string_literal: true

# An image uploaded with the docs, found by its filename so a doc body can embed it as
# `![[name.png]]` (Obsidian) or `![alt](name.png)`.
class DocImage < ApplicationRecord
  TYPES = %w[image/png image/jpeg image/webp image/gif].freeze
  EXTENSIONS = %w[.png .jpg .jpeg .webp .gif].freeze
  MAX_BYTES = 5.megabytes

  EMBED = /!\[\[([^\]|]+?)(?:\|([^\]]*))?\]\]/
  LINK = /!\[([^\]]*)\]\(([^)\s]+)((?:\s+"[^"]*")?)\)/

  has_one_attached :file

  validates :name, presence: true, uniqueness: true, length: { maximum: 255 }
  validate :file_is_a_small_image

  def self.image_name?(name) = EXTENSIONS.include?(File.extname(name.to_s).downcase)

  # A stored image is referred to by a relative path; absolute URLs and data URIs are left to the browser.
  def self.key(path)
    return if path.to_s.match?(%r{\A\s*(?:[a-z][a-z0-9+.-]*:|/)}i)

    name = File.basename(path.to_s).strip.downcase
    name if image_name?(name)
  end

  # Every image filename a markdown body refers to, as lookup keys.
  def self.referenced_keys(text)
    names = text.to_s.scan(EMBED).map(&:first) + text.to_s.scan(LINK).map { |_, path, _| path }
    names.filter_map { |name| key(name) }.uniq
  end

  # Rewrites embeds and relative image links to the stored image's URL. Unknown names are left as written.
  def self.resolve(text)
    keys = referenced_keys(text)
    return text.to_s if keys.empty?

    urls = where(name: keys).with_attached_file.to_h { |image| [ image.name, image.url ] }
    text.to_s
        .gsub(EMBED) { (url = urls[key($1)]) ? "![#{$2.to_s.match?(/\A\s*\d*\s*\z/) ? '' : $2}](#{url})" : $& }
        .gsub(LINK) { (url = urls[key($2)]) ? "![#{$1}](#{url}#{$3})" : $& }
  end

  def url
    return file.url if file.service.public?

    Rails.application.routes.url_helpers.rails_storage_proxy_path(file, only_path: true)
  end

  private

  def file_is_a_small_image
    return errors.add(:file, "is missing") unless file.attached?

    errors.add(:file, "must be PNG, JPEG, WebP or GIF") unless file.blob.content_type.in?(TYPES)
    errors.add(:file, "must be under #{MAX_BYTES / 1.megabyte} MB") if file.blob.byte_size.to_i > MAX_BYTES
  end
end
