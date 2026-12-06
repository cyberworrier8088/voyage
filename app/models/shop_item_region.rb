# frozen_string_literal: true

class ShopItemRegion < ApplicationRecord
  enum :region, {
    usa: 0, canada: 1, india: 2, asia: 3, europe: 4,
    uk: 5, oceania: 6, africa: 7, south_america: 8
  }, validate: true

  LABELS = {
    "usa" => "USA", "canada" => "Canada", "india" => "India", "asia" => "Asia",
    "europe" => "Europe (EU)", "uk" => "UK", "oceania" => "Oceania",
    "africa" => "Africa", "south_america" => "South America"
  }.freeze

  # Full names spelled out (never %w) alongside codes, since Hack Club Auth sends whichever the account typed.
  REGION_COUNTRIES = {
    "usa" => [ "usa", "us", "united states", "united states of america", "america" ],
    "canada" => [ "canada", "ca" ],
    "india" => [ "india", "in" ],
    "asia" => [ "singapore", "sg", "japan", "jp", "korea", "kr", "south korea",
                "philippines", "ph", "indonesia", "id", "vietnam", "vn",
                "malaysia", "my", "thailand", "th" ],
    "europe" => [ "germany", "de", "france", "fr", "netherlands", "nl", "sweden", "se",
                  "spain", "es", "italy", "it", "poland", "pl", "austria", "at", "belgium", "be",
                  "bulgaria", "bg", "croatia", "hr", "cyprus", "cy", "czechia", "czech republic", "cz",
                  "denmark", "dk", "estonia", "ee", "finland", "fi", "greece", "gr", "hungary", "hu",
                  "ireland", "ie", "latvia", "lv", "lithuania", "lt", "luxembourg", "lu", "malta", "mt",
                  "portugal", "pt", "romania", "ro", "slovakia", "sk", "slovenia", "si" ],
    "uk" => [ "united kingdom", "uk", "gb", "britain", "great britain",
              "england", "scotland", "wales", "northern ireland" ],
    "oceania" => [ "australia", "au", "new zealand", "nz" ],
    "africa" => [ "south africa", "za", "nigeria", "ng", "kenya", "ke",
                  "ghana", "gh", "egypt", "eg", "morocco", "ma" ],
    "south_america" => [ "brazil", "br", "argentina", "ar", "chile", "cl",
                         "colombia", "co", "peru", "pe", "ecuador", "ec", "uruguay", "uy" ]
  }.freeze

  COUNTRY_REGIONS = REGION_COUNTRIES.each_with_object({}) do |(region, countries), map|
    countries.each { |country| map[country] = region }
  end.freeze

  def self.covers_country?(country) = COUNTRY_REGIONS.key?(country.to_s.downcase.squish)

  def self.region_for_country(country)
    COUNTRY_REGIONS[country.to_s.downcase.squish].presence || "usa"
  end

  belongs_to :shop_item

  validates :hours, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  # Zero hours would price the item at 0 coins: a blank form field would read as a free one at the till.
  validates :hours, numericality: { greater_than: 0, only_integer: true }, if: :priced?
  validates :region, uniqueness: { scope: :shop_item_id }

  def label = LABELS.fetch(region)

  # A row with a verdict records why the region cannot buy it; the item is not offered there however many hours it lists.
  def available? = unavailable_reason.blank?

  def priced? = available? && !shop_item&.tutorial_reward?
end
