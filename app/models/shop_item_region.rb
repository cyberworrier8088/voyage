# frozen_string_literal: true

class ShopItemRegion < ApplicationRecord
  enum :region, {
    usa: 0, canada: 1, south_asia: 2, asia: 3, europe: 4,
    uk: 5, oceania: 6, africa: 7, south_america: 8
  }, validate: true

  LABELS = {
    "usa" => "USA", "canada" => "Canada", "south_asia" => "South Asia", "asia" => "Asia",
    "europe" => "Europe (EU)", "uk" => "UK", "oceania" => "Oceania",
    "africa" => "Africa", "south_america" => "Latin America & Caribbean"
  }.freeze

  # Every ISO 3166 code, so every member has a region for the tutorial stickers.
  REGION_CODES = {
    "usa" => %w[US PR GU VI AS MP UM],
    "canada" => %w[CA PM],
    "south_asia" => %w[IN PK BD LK NP BT MV AF],
    "asia" => %w[CN HK MO TW JP KR KP MN SG PH ID VN MY TH KH LA MM BN TL
                 KZ KG TJ TM UZ AE SA QA KW BH OM YE IQ IR IL PS JO LB SY TR AM AZ GE],
    "europe" => %w[DE FR NL SE ES IT PL AT BE BG HR CY CZ DK EE FI GR HU IE LV LT LU MT PT RO SK SI
                   AD AL BA BY CH FO GL IS LI MC MD ME MK NO RS RU SM SJ UA VA AX],
    "uk" => %w[GB IM JE GG GI FK SH GS IO],
    "oceania" => %w[AU NZ PG FJ SB VU NC PF WS TO TV KI NR FM MH PW CK NU TK WF NF PN CX CC HM AQ],
    "africa" => %w[ZA NG KE GH EG MA DZ TN LY SD SS ET ER DJ SO UG TZ RW BI CD CG CF CM GA GQ ST
                   TD NE ML BF SN GM GW GN SL LR CI TG BJ MR CV AO ZM ZW MW MZ BW NA LS SZ MG
                   MU SC KM RE YT EH TF],
    "south_america" => %w[BR AR CL CO PE EC UY PY BO VE GY SR GF BV MX BZ GT SV HN NI CR PA
                          CU DO HT JM BS BB TT AG DM GD KN LC VC AI AW BM BQ BL CW GP KY MF MQ MS SX TC VG]
  }.freeze

  # Full names spelled out (never %w), since Hack Club Auth sends whichever the account typed.
  REGION_NAMES = {
    "usa" => [ "usa", "united states", "united states of america", "america" ],
    "canada" => [ "canada" ],
    "south_asia" => [ "india", "pakistan", "bangladesh", "sri lanka", "nepal", "bhutan", "maldives", "afghanistan" ],
    "asia" => [ "singapore", "japan", "korea", "south korea", "philippines", "indonesia", "vietnam",
                "malaysia", "thailand", "china", "hong kong", "taiwan" ],
    "europe" => [ "germany", "france", "netherlands", "sweden", "spain", "italy", "poland", "austria",
                  "belgium", "bulgaria", "croatia", "cyprus", "czechia", "czech republic", "denmark",
                  "estonia", "finland", "greece", "hungary", "ireland", "latvia", "lithuania",
                  "luxembourg", "malta", "portugal", "romania", "slovakia", "slovenia" ],
    "uk" => [ "united kingdom", "uk", "britain", "great britain", "england", "scotland", "wales", "northern ireland" ],
    "oceania" => [ "australia", "new zealand" ],
    "africa" => [ "south africa", "nigeria", "kenya", "ghana", "egypt", "morocco" ],
    "south_america" => [ "brazil", "argentina", "chile", "colombia", "peru", "ecuador", "uruguay", "mexico" ]
  }.freeze

  COUNTRY_REGIONS = REGION_CODES.merge(REGION_NAMES) { |_, codes, names| codes.map(&:downcase) + names }
    .each_with_object({}) { |(region, countries), map| countries.each { |country| map[country] = region } }
    .freeze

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
