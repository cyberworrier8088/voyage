# frozen_string_literal: true

# Creates or updates shop items from a ShopExport JSON file, matched by name among live items.
# Every row is checked first; one bad row imports nothing. Pictures are downloaded after the rows
# are saved, so a slow or dead image host can't hold the transaction open or fail the import.
class ShopImport
  include ActiveModel::Model

  MAX_BYTES = 5.megabytes
  MAX_ITEMS = 500

  FIELDS = (ShopExport::SCALAR + %w[image regions sources options]).freeze
  REGION_FIELDS = %w[region hours unavailable_reason].freeze
  SOURCE_FIELDS = %w[region vendor url].freeze
  OPTION_FIELDS = %w[name position values].freeze
  VALUE_FIELDS = %w[label available position].freeze

  Entry = Data.define(:item, :row)

  attr_reader :created, :updated, :pictured, :warnings

  def initialize(file:, actor:, replace_images: false)
    @file = file
    @actor = actor
    @replace_images = replace_images
    @created = @updated = @pictured = 0
    @warnings = []
  end

  def run
    return false unless (entries = prepare)

    ShopItem.transaction { entries.each { |entry| save(entry) } }
    entries.each { |entry| fetch_image(entry) }
    true
  rescue ActiveRecord::RecordInvalid => e
    reject("#{@saving}: #{e.record.class.model_name.human.downcase} #{e.record.errors.full_messages.to_sentence.downcase_first}")
    false
  end

  def summary
    text = "#{created} created, #{updated} updated, #{pictured} #{'picture'.pluralize(pictured)} downloaded."
    warnings.any? ? "#{text} #{warnings.size} #{'picture'.pluralize(warnings.size)} skipped: #{warnings.to_sentence}." : text
  end

  private

  attr_reader :file, :actor

  def prepare
    rows = parse or return
    entries = rows.each_with_index.filter_map { |row, index| build(row, index + 1) }
    flag_duplicate_names(entries)
    entries if errors.empty?
  end

  def parse
    return reject("Choose a JSON file.") if file.blank?
    return reject("The file is over #{MAX_BYTES / 1.megabyte} MB.") if file.size > MAX_BYTES

    data = JSON.parse(file.read)
    rows = data.is_a?(Hash) ? data["items"] : data
    return reject("The file must be a list of items, or an export with an \"items\" list.") unless rows.is_a?(Array)
    return reject("Import at most #{MAX_ITEMS} items at a time.") if rows.size > MAX_ITEMS

    rows
  rescue JSON::ParserError => e
    reject("The file isn't valid JSON (#{e.message.truncate(120)}).")
  end

  def build(row, number)
    return reject("Item #{number} isn't an object.") unless row.is_a?(Hash)
    return reject("Item #{number} has no name.") if row["name"].blank?

    unknown = row.keys - FIELDS
    return reject("#{row['name']} has unknown #{'field'.pluralize(unknown.size)}: #{unknown.join(', ')}") if unknown.any?

    item = ShopItem.live.find_or_initialize_by(name: row["name"].to_s.strip)
    item.assign_attributes(row.slice(*ShopExport::SCALAR))
    return reject("#{row['name']}: #{item.errors.full_messages.to_sentence}") unless item.valid?

    check_nested(row) ? Entry.new(item: item, row: row) : nil
  end

  def check_nested(row)
    name = row["name"]
    lists = { "regions" => REGION_FIELDS, "sources" => SOURCE_FIELDS, "options" => OPTION_FIELDS }
    lists.all? do |key, fields|
      next true unless row.key?(key)
      next reject("#{name}: #{key} must be a list.") unless row[key].is_a?(Array)

      row[key].all? { |entry| check_fields(name, key, entry, fields) }
    end && Array(row["options"]).all? do |option|
      Array(option["values"]).all? { |value| check_fields(name, "option values", value, VALUE_FIELDS) }
    end
  end

  def check_fields(name, key, entry, fields)
    return reject("#{name}: each of #{key} must be an object.") unless entry.is_a?(Hash)

    unknown = entry.keys - fields
    unknown.empty? || reject("#{name}: #{key} have unknown #{'field'.pluralize(unknown.size)}: #{unknown.join(', ')}")
  end

  def flag_duplicate_names(entries)
    entries.group_by { |entry| entry.item.name.downcase }.each do |_name, same|
      reject("#{same.first.item.name} appears #{same.size} times in the file.") unless same.one?
    end
  end

  def save(entry)
    item, row = entry.item, entry.row
    @saving = item.name
    new_record = item.new_record?
    item.save!

    diff = item.tracked_changes
    diff["regions"] = replace_regions(item, row["regions"]) if row.key?("regions")
    diff["sources"] = replace_sources(item, row["sources"]) if row.key?("sources")
    diff["options"] = replace_options(item, row["options"]) if row.key?("options")
    diff.compact!

    if new_record
      AdminAction.record(actor: actor, target: item, action: "shop_item.created")
      @created += 1
    else
      item.record_version!(actor: actor, diff: diff)
      @updated += 1
    end
  end

  def replace_regions(item, rows)
    was = item.shop_item_regions.map { |r| [ r.region, r.hours, r.unavailable_reason ] }.sort
    item.shop_item_regions.destroy_all
    rows.each { |fields| item.shop_item_regions.create!(fields.slice(*REGION_FIELDS)) }
    now = item.shop_item_regions.reload.map { |r| [ r.region, r.hours, r.unavailable_reason ] }.sort
    { "from" => was.size, "to" => now.size } unless was == now
  end

  def replace_sources(item, rows)
    was = item.shop_item_sources.map { |s| [ s.region, s.vendor, s.url ] }.sort
    item.shop_item_sources.destroy_all
    rows.each { |fields| item.shop_item_sources.create!(fields.slice(*SOURCE_FIELDS)) }
    now = item.shop_item_sources.reload.map { |s| [ s.region, s.vendor, s.url ] }.sort
    { "from" => was.size, "to" => now.size } unless was == now
  end

  def replace_options(item, rows)
    was = item.shop_item_options.map(&:name)
    item.shop_item_options.destroy_all
    rows.each do |fields|
      option = item.shop_item_options.create!(fields.slice("name", "position"))
      Array(fields["values"]).each { |value| option.shop_option_values.create!(value.slice(*VALUE_FIELDS)) }
    end
    now = item.shop_item_options.reload.map(&:name)
    { "from" => was.join(", "), "to" => now.join(", ") } unless was == now
  end

  # The picture is replaced only when asked, so re-importing an export doesn't re-download every image.
  def fetch_image(entry)
    item, url = entry.item, entry.row["image"].to_s.strip
    return if url.blank? || (item.image.attached? && !@replace_images)

    response = SafeHttp.get(url, max_bytes: ShopItem::IMAGE_MAX_BYTES + 1)
    type = Marcel::MimeType.for(StringIO.new(response.body), declared_type: response.content_type)
    return warn(item, "HTTP #{response.status}") unless response.ok?
    return warn(item, "is #{type}, not an image") unless type.in?(ShopItem::IMAGE_TYPES)
    return warn(item, "is over #{ShopItem::IMAGE_MAX_BYTES / 1.megabyte} MB") if response.body.bytesize > ShopItem::IMAGE_MAX_BYTES

    item.image.attach(io: StringIO.new(response.body), content_type: type, identify: false,
                      filename: "#{item.name.parameterize}.#{Marcel::Magic.new(type).extensions.first}")
    item.save ? @pictured += 1 : warn(item, item.errors.full_messages.to_sentence)
  rescue SafeHttp::Error => e
    warn(item, e.message)
  end

  def warn(item, message)
    warnings << "#{item.name} (#{message})"
    nil
  end

  def reject(message)
    errors.add(:base, message)
    nil
  end
end
