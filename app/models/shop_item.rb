# frozen_string_literal: true

# One thing the shop sells. The price is not on this record: it lives on the
# per-region rows, because the whole point of the catalogue is that the same
# item costs a different number of hours depending on where it ships.
#
# `unavailable` and `hidden` both keep the item on the shop, marked as such;
# neither removes it. Only deletion does that, and even then the row stays.
class ShopItem < ApplicationRecord
  include AttachedMedia
  TIERS = { micro: 0, small: 1, mid: 2, large: 3, flagship: 4, grant: 5 }.freeze

  # What it is, which is not what it costs: the shop's categories are these, and
  # the tiers are only the price band the catalogue was priced in. The order is
  # the order they are grouped in.
  KINDS = { hardware: 0, tools: 1, computers: 2, fun: 3, grant: 4 }.freeze

  # `humanize` gets three of the five right and reads wrong on the other two:
  # "Fun" is a mood and "Grant" is a verb.
  KIND_LABELS = { "hardware" => "Hardware", "tools" => "Tools & kit",
                  "computers" => "Computers", "fun" => "Fun stuff",
                  "grant" => "Grants" }.freeze

  enum :tier, TIERS, validate: true
  # Prefixed because `grant` is both a price band and a category, and an unprefixed
  # `grant?` would already be the tier's. `item.kind_grant?` says which is meant.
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

  # The prize's picture, held the same way a submission's screenshot is. It is
  # an attachment rather than a URL because the CSP allows images from self,
  # data and blob and nothing else, so a picture on somebody else's host
  # renders as a broken image however good the URL is.
  has_one_attached :image

  accepts_nested_attributes_for :shop_item_sources, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["vendor"].blank? || attrs["url"].blank? }
  accepts_nested_attributes_for :shop_item_options, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["name"].blank? }

  scope :listed, -> { where.not(status: :hidden) }
  # Featured first wherever items are listed. Written as one scope because the
  # categories, the "All" tab and anything added later have to agree about it: a
  # pick that is pinned on one tab and buried on the next is not a pick.
  scope :featured_first, -> { order(featured: :desc) }
  # And gemmed items under them. A boolean and not `gem_cost: :desc`: what
  # leads a category is "this one asks for gems at all", and a two-gem prize
  # standing over a one-gem prize would be sorting on a number nobody is
  # reading as a rank.
  scope :gemmed_first, -> { order(Arel.sql("shop_items.gem_cost > 0 DESC")) }
  # `image_attachment:` because the shop draws a card per item, and a lazy
  # attachment row per card was one query each on the busiest page in the shop.
  scope :with_region_data, -> { includes(:shop_item_regions, :shop_sales, image_attachment: :blob) }

  # --- Finding one in the back office ------------------------------------
  #
  # The catalogue is fifty prizes across five categories and nine regions, which
  # is past the size anybody scrolls. These are the questions an admin actually
  # arrives with, as scopes rather than as `where` clauses written out in the
  # controller, so the awkward two can be read once here.
  scope :named_like, ->(term) { where("name ILIKE :t OR description ILIKE :t", t: term) }
  scope :featured, -> { where(featured: true) }
  scope :gemmed, -> { where(gem_cost: 1..) }
  # Nothing left in stock. Unlimited stock is a NULL and is never this.
  scope :sold_out, -> { where(stock: 0) }
  # A subquery rather than a join, because a join to the region rows multiplies
  # the item by however many regions matched and the list would show it twice.
  scope :sells_in, lambda { |region|
    where(id: ShopItemRegion.where(region: region, unavailable_reason: nil).select(:shop_item_id))
  }
  # Priced nowhere at all: an import that half-landed, or every region banned
  # it. Nobody can buy one of these anywhere, which is worth being able to ask.
  scope :sold_nowhere, lambda {
    where.not(id: ShopItemRegion.where(unavailable_reason: nil).select(:shop_item_id))
  }

  validates :name, presence: true, length: { maximum: 120 }
  validates :stock, numericality: { greater_than_or_equal_to: 0, only_integer: true },
            allow_nil: true
  # Gems are scarce on purpose. The cap is not a technical limit, it is a
  # reminder that a price nobody can reach is not a price.
  validates :gem_cost, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100,
                                       only_integer: true }
  # No SVG: it renders scripts when served from this origin, so an uploaded
  # one is stored XSS wearing an image extension. Raster formats only.
  IMAGE_TYPES = %w[image/png image/jpeg image/gif image/webp image/avif].freeze
  IMAGE_MAX_BYTES = 5.megabytes

  validates_attached_media :image, types: IMAGE_TYPES, max_bytes: IMAGE_MAX_BYTES,
                           type_message: "must be an image (PNG, JPEG, GIF, WebP or AVIF)",
                           size_message: "must be smaller than %{mb}MB"
  validate :image_url_must_be_local

  def kind_label = KIND_LABELS.fetch(kind, kind.to_s.humanize)

  # --- Picture -----------------------------------------------------------

  # Shown when an item has no picture of its own. A real file, not a remote
  # placeholder service: the CSP would refuse the latter, and a broken image is
  # a worse answer than an honest one.
  UNPICTURED = "/shop/unpictured.svg"

  # What to hand `image_tag`. The attachment wins; `image_url` is still read
  # for the rows that carry a path into `public/`, and anything else falls back
  # rather than rendering a picture the browser will refuse to load.
  def picture
    return image if image.attachment&.persisted?
    return image_url if local_image_url?

    UNPICTURED
  end

  def pictured? = image.attachment&.persisted? || local_image_url?

  # --- Regions -----------------------------------------------------------

  # The enum reader hands back a string, so the lookup compares strings.
  def region_row(region)
    shop_item_regions.find { |row| row.region == region.to_s }
  end

  # Nil when this region cannot buy it at all: no row means not offered, and a
  # row carrying a ban verdict means offered nowhere near legally. Either way
  # the region tab does not render the item.
  def price_in(region)
    row = region_row(region)
    return nil if row.nil? || !row.available?

    active_sale ? active_sale.coins : self.class.coins_for_hours(row.hours)
  end

  def available_regions = shop_item_regions.select(&:available?).map(&:region)

  # The lowest anybody pays for it, and nil when nobody can buy it anywhere.
  # A sale is one price everywhere, so it is the answer on its own.
  def cheapest_price
    rows = shop_item_regions.select(&:available?)
    return nil if rows.empty?
    return active_sale.coins if active_sale

    rows.map { |row| self.class.coins_for_hours(row.hours) }.min
  end

  # What a list quotes. Given a region it is that region's price; given none it
  # is the cheapest, because "from 71 coins" is the only honest single number
  # for a thing whose price is the point of the region rows.
  def list_price(region = nil)
    region.present? ? price_in(region) : cheapest_price
  end

  # Asks for gems as well as coins. Drawn differently in the shop, because a
  # price a participant cannot pay yet has to be legible as such before they
  # click it and read why.
  def gemmed? = gem_cost.positive?

  # --- Price -------------------------------------------------------------

  COINS_PER_HOUR = 6.5

  # Hours on a catalogue row are whole numbers, the rate is not, so the product
  # is rounded down rather than to nearest: a price that rounded up would ask
  # for a coin the shop never quoted. Every price in the app goes through here
  # so the shop, the item page and the till cannot disagree about the rounding.
  def self.coins_for_hours(hours) = (hours * COINS_PER_HOUR).floor

  # One sale at a time per item; the most recently created wins if an admin
  # overlaps two.
  # Read off the loaded association rather than through a `where`, because
  # `with_region_data` has already preloaded the sales and a `where` on an
  # association throws that preload away and goes back to the database once
  # per item. The shop asks each item for this three times — once inside
  # `price_in` and twice in the card — so on a page of fifty that was a few
  # hundred queries to render one page.
  #
  # Memoised against the clock it was asked about, not keyed on it: the key
  # used to be `Time.current`, a new value on every call, so the memo never
  # once hit.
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

  # Called inside the purchase transaction. Returns false rather than raising
  # so the caller can answer with a sentence instead of a 500.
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

  # Append-only, like every other trail here. Written by the admin update, so
  # a participant-facing write never lands in it.
  def record_version!(actor:, diff:)
    shop_item_versions.create!(actor: actor, diff: diff) if diff.present?
  end

  # The from/to pairs a version row carries, for the item's own columns. Nested
  # things (region prices, sources, options) are summarised by the controller,
  # which is the only place that knows what the form changed.
  def tracked_changes = saved_changes.slice(:name, :tier, :kind, :description, :image_url,
                                            :stock, :status, :featured, :gem_cost,
                                            :fulfilment_instructions)

  private

  # A same-origin path like `/shop/unpictured.svg`. A scheme or a leading `//`
  # both mean somebody else's host, which the CSP refuses.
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
