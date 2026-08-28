# frozen_string_literal: true

# Wipes and reseeds a development database to a known state. The prize
# catalogue is kept (see CATALOGUE_TABLES).
#
# Uses `DELETE FROM` rather than `db:drop`: this runs inside a live request,
# and dropping the file under the connection pool would take the server down.
# Schema is untouched — data only, no migration replay.
module DevReset
  # Clearing schema_migrations would make the app think no migration had run.
  PROTECTED_TABLES = %w[schema_migrations ar_internal_metadata].freeze

  # One-off import from a pricing spreadsheet; seeds don't rebuild it, so it's
  # excluded from the wipe. None reference `users`. The shop's transactional
  # tables (shop_orders, shop_sales, shop_item_versions) do reference users
  # and are still wiped.
  CATALOGUE_TABLES = %w[
    shop_items shop_item_options shop_option_values shop_item_regions shop_item_sources
  ].freeze

  KEPT_RECORD_TYPES = %w[ShopItem].freeze

  def self.run!
    raise "Refusing to reset production." if Rails.env.production?

    # Attachments before rows: Blob#purge on an attached blob swallows the FK
    # error and skips the file, so purge attachments first. Prize pictures are
    # skipped since their items are kept.
    ActiveStorage::Attachment.where.not(record_type: KEPT_RECORD_TYPES).find_each(&:purge)
    ActiveStorage::Blob.where.missing(:attachments).find_each(&:purge)

    # FK checks off for the wipe: table creation order (what `connection.tables`
    # returns) isn't a valid deletion order under the constraints.
    connection.transaction do
      connection.disable_referential_integrity do
        tables.each { |table| connection.delete("DELETE FROM #{connection.quote_table_name(table)}") }
      end
      reset_autoincrement
    end

    Rails.application.load_seed
  end

  def self.connection = ActiveRecord::Base.connection

  def self.tables = connection.tables - PROTECTED_TABLES - CATALOGUE_TABLES

  # Emptying a table doesn't reset its PK sequence; do it explicitly.
  def self.reset_autoincrement
    tables.each { |table| connection.reset_pk_sequence!(table) }
  end
end
