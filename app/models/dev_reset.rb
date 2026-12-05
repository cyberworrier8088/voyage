# frozen_string_literal: true

# Uses `DELETE FROM` rather than `db:drop`: this runs inside a live request, and dropping the file under the connection pool would take the server down.
module DevReset
  # Clearing schema_migrations would make the app think no migration had run.
  PROTECTED_TABLES = %w[schema_migrations ar_internal_metadata].freeze

  # The shop's transactional tables (shop_orders, shop_sales, shop_item_versions) reference users and are still wiped; the catalogue tables do not.
  # Campaign enrollments, step actions and completions reference users too, so only the campaign definitions stay.
  KEPT_TABLES = %w[
    shop_items shop_item_options shop_option_values shop_item_regions shop_item_sources docs
    campaigns campaign_steps
  ].freeze

  KEPT_RECORD_TYPES = %w[ShopItem Doc].freeze

  LOCAL_HOSTS = [ nil, "", "localhost", "127.0.0.1", "::1" ].freeze

  class Refused < StandardError; end

  def self.run!
    raise Refused, "Refusing to reset production." if Rails.env.production?
    raise Refused, "Refusing to reset a database on another host." unless LOCAL_HOSTS.include?(connection.pool.db_config.host)
    raise Refused, "Refusing to reset while uploads are stored in R2." if Rails.configuration.active_storage.service.to_s == "r2"

    # Attachments before rows: Blob#purge on an attached blob swallows the FK error and skips the file if rows go first.
    ActiveStorage::Attachment.where.not(record_type: KEPT_RECORD_TYPES).find_each(&:purge)
    ActiveStorage::Blob.where.missing(:attachments).find_each(&:purge)

    connection.transaction do
      connection.disable_referential_integrity do
        tables.each { |table| connection.delete("DELETE FROM #{connection.quote_table_name(table)}") }
        Doc.update_all(updated_by_id: nil)
      end
      reset_autoincrement
    end

    Rails.application.load_seed
  end

  def self.connection = ActiveRecord::Base.connection

  def self.tables = connection.tables - PROTECTED_TABLES - KEPT_TABLES

  def self.reset_autoincrement
    tables.each { |table| connection.reset_pk_sequence!(table) }
  end
end
