# frozen_string_literal: true

# Price lives on the per-region rows, not here: the same item costs a
# different number of hours depending on where it ships.
class ShopItem < ApplicationRecord
  include AttachedMedia
  TIERS = { micro: 0, small: 1, mid: 2, large: 3, flagship: 4, grant: 5 }.freeze

  # Category, distinct from tier (the price band).
  KINDS = { hardware: 0, tools: 1, computers: 2, fun: 3, grant: 4 }.freeze

  # `humanize` misreads "fun" and "grant", so labels are spelled out explicitly.
  KIND_LABELS = { "hardware" => "Hardware", "tools" => "Tools & kit",
                  "computers" => "Computers", "fun" => "Fun stuff",
                  "grant" => "Grants" }.freeze

  enum :tier, TIERS, validate: true
  # Prefixed so `kind_grant?` doesn't collide with the tier's own `grant?`.
  enum :kind, KINDS, validate: true, prefix: :kind
  enum :status, { active: 0, unavailable: 1, hidden: 2 }, validate: true

  has_many :shop_item_regions, dependent: :destroy, inverse_of: :shop_item
  has_many :shop_item_sources, dependent: :destroy, inverse_of: :shop_item
  has_many :shop_item_options, -> { order(:position) }, dependent: :destroy,
           inverse_of: :shop_item
  has_many :shop_sales, dependent: :destroy, inverse_of: :shop_item
  has_many :shop_orders, dependent: :restrict_with_error
  has_many :shop_item_versions, -> { newest_first }, dependent: :delete_all,
           inverse_of: :shop_item

  # Attachment, not a URL: CSP only allows images from self/data/blob, so an
  # external host would render as a broken image.
  has_one_attached :image

  accepts_nested_attributes_for :shop_item_sources, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["vendor"].blank? || attrs["url"].blank? }
  accepts_nested_attributes_for :shop_item_options, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["name"].blank? }

  scope :listed, -> { where.not(status: :hidden) }
  scope :featured_first, -> { order(featured: :desc) }
  # Boolean, not `gem_cost: :desc`: sorts on "asks for gems at all", not amount.
  scope :gemmed_first, -> { order(Arel.sql("shop_items.gem_cost > 0 DESC")) }
  scope :with_region_data, -> { includes(:shop_item_regions, :shop_sales, image_attachment: :blob) }

  # --- Finding one in the back office ------------------------------------
  scope :named_like, ->(term) { where("name ILIKE :t OR description ILIKE :t", t: term) }
  scope :featured, -> { where(featured: true) }
  scope :gemmed, -> { where(gem_cost: 1..) }
  scope :sold_out, -> { where(stock: 0) }
  # Subquery, not a join: a join would multiply matched items across regions.
  scope :sells_in, lambda { |region|
    where(id: ShopItemRegion.where(region: region, unavailable_reason: nil).select(:shop_item_id))
  }
  # Not offered in any region (half-landed import, or banned everywhere).
  scope :sold_nowhere, lambda {
    where.not(id: ShopItemRegion.where(unavailable_reason: nil).select(:shop_item_id))
  }

  validates :name, presence: true, length: { maximum: 120 }
  validates :stock, numericality: { greater_than_or_equal_to: 0, only_integer: true },
            allow_nil: true
  validates :gem_cost, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100,
                                       only_integer: true }
  # No SVG: it can execute scripts when served from this origin (stored XSS).
  IMAGE_TYPES = %w[image/png image/jpeg image/gif image/webp image/avif].freeze
  IMAGE_MAX_BYTES = 5.megabytes

  validates_attached_media :image, types: IMAGE_TYPES, max_bytes: IMAGE_MAX_BYTES,
                           type_message: "must be an image (PNG, JPEG, GIF, WebP or AVIF)",
                           size_message: "must be smaller than %{mb}MB"
  validate :image_url_must_be_local

  def kind_label = KIND_LABELS.fetch(kind, kind.to_s.humanize)

  # --- Picture -----------------------------------------------------------

  # Local file, not a remote placeholder service: CSP would block that.
  UNPICTURED = "/shop/unpictured.svg"

  # Attachment wins; falls back to a local image_url, then UNPICTURED.
  def picture
    return image if image.attachment&.persisted?
    return image_url if local_image_url?

    UNPICTURED
  end

  def pictured? = image.attachment&.persisted? || local_image_url?

  # --- Regions -----------------------------------------------------------

  def region_row(region)
    shop_item_regions.find { |row| row.region == region.to_s }
  end

  # Nil when unavailable: no row (not offered) or a row with a ban verdict.
  def price_in(region)
    row = region_row(region)
    return nil if row.nil? || !row.available?

    active_sale ? active_sale.coins : self.class.coins_for_hours(row.hours)
  end

  def available_regions = shop_item_regions.select(&:available?).map(&:region)

  # Lowest price across regions; nil if unavailable everywhere.
  def cheapest_price
    rows = shop_item_regions.select(&:available?)
    return nil if rows.empty?
    return active_sale.coins if active_sale

    rows.map { |row| self.class.coins_for_hours(row.hours) }.min
  end

  # Region's price if given, else the cheapest ("from X coins").
  def list_price(region = nil)
    region.present? ? price_in(region) : cheapest_price
  end

  def gemmed? = gem_cost.positive?

  # --- Price -------------------------------------------------------------

  COINS_PER_HOUR = 6.5

  # Rounds down, never up, so a price never asks for a coin never quoted.
  # Single source of truth so shop/item-page/till never disagree.
  def self.coins_for_hours(hours) = (hours * COINS_PER_HOUR).floor

  # Reads off the preloaded association (not `.where`, which would re-query
  # per item — this is called 3x per item on a page of 50). Most recent sale
  # wins on overlap. Memoized on `at` itself, not `Time.current` at call time,
  # so repeated calls in one request actually hit the memo.
  def active_sale(at: Time.current)
    return @active_sale if defined?(@active_sale) && @active_sale_at == at

    @active_sale_at = at
    @active_sale = shop_sales.select { |sale| sale.starts_at <= at && sale.ends_at >= at }
                             .max_by(&:created_at)
  end

  # --- Stock -------------------------------------------------------------

  def unlimited_stock? = stock.nil?

  def in_stock?(quantity = 1)
    unlimited_stock? || stock >= quantity
  end

  # Returns false (doesn't raise) so the caller can show a message, not a 500.
  def take_from_stock!(quantity)
    return true if unlimited_stock?

    affected = self.class.where(id: id).where("stock >= ?", quantity)
                      .update_all([ "stock = stock - ?", quantity ])
    reload
    affected == 1
  end

  def return_to_stock!(quantity)
    return if unlimited_stock?

    self.class.where(id: id).update_all([ "stock = stock + ?", quantity ])
    reload
  end

  # --- Versions ----------------------------------------------------------

  # Append-only; written only by the admin update.
  def record_version!(actor:, diff:)
    shop_item_versions.create!(actor: actor, diff: diff) if diff.present?
  end

  # Own-column changes only; nested changes (regions, sources, options) are
  # summarised by the controller instead.
  def tracked_changes = saved_changes.slice(:name, :tier, :kind, :description, :image_url,
                                            :stock, :status, :featured, :gem_cost,
                                            :fulfilment_instructions)

  private

  # Same-origin path only; a scheme or leading `//` means another host, blocked by CSP.
  def local_image_url?
    url = image_url.to_s.strip
    url.start_with?("/") && !url.start_with?("//")
  end

  def image_url_must_be_local
    return if image_url.blank? || local_image_url?

    errors.add(:image_url, "must be a path on this site, like /shop/pico.webp. " \
                           "Attach a picture instead to upload one.")
  end
end
