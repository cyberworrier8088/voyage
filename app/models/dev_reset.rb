# frozen_string_literal: true

# Wipes the rows and reseeds, so a poked-at development copy can be put back
# to a known state without dropping to a terminal. The prize catalogue is the
# exception and stays: see CATALOGUE_TABLES.
#
# `DELETE FROM` rather than `db:drop`, because this runs inside a live request
# and dropping the file under the connection pool would take the server with
# it. The schema is untouched: this clears data, it does not replay migrations.
#
# Refuses production the way db/seeds.rb does, so the guard survives somebody
# later drawing the route somewhere else.
module DevReset
  # Clearing `schema_migrations` would leave the app convinced no migration
  # had ever run.
  PROTECTED_TABLES = %w[schema_migrations ar_internal_metadata].freeze

  # The prize catalogue came in from the pricing spreadsheet as a one-off
  # import and the seeds do not build it, so wiping these tables emptied the
  # shop with nothing to put it back. None of them point at `users`, so they
  # survive the users going without leaving a dangling foreign key. The
  # transactional side of the shop -- `shop_orders`, `shop_sales` and
  # `shop_item_versions`, all of which do reference a user -- is not here and
  # still goes.
  CATALOGUE_TABLES = %w[
    shop_items shop_item_options shop_option_values shop_item_regions shop_item_sources
  ].freeze

  # The `record_type` on an attachment belonging to something the wipe keeps.
  KEPT_RECORD_TYPES = %w[ShopItem].freeze

  def self.run!
    raise "Refusing to reset production." if Rails.env.production?

    # Before the rows go: a truncated attachments table would leave every
    # screenshot in storage/ with nothing pointing at it. Attachments first,
    # because `Blob#purge` on an attached blob swallows the foreign key error
    # and returns without touching the file.
    #
    # A prize picture is skipped, because the item it hangs off is kept: an
    # item that survived the reset with its photograph purged would fall back
    # to a placeholder and look like a half-finished import.
    ActiveStorage::Attachment.where.not(record_type: KEPT_RECORD_TYPES).find_each(&:purge)
    # Only the blobs nothing points at any more. `where.missing` is the same
    # left join `purge_later` uses to decide a blob is unreferenced.
    ActiveStorage::Blob.where.missing(:attachments).find_each(&:purge)

    # Foreign keys off for the length of the wipe: `connection.tables` comes
    # back in the order the tables were created, which is not an order the
    # constraints allow them to be emptied in, and a table added later moves
    # the problem around rather than fixing it.
    connection.transaction do
      connection.disable_referential_integrity do
        tables.each { |table| connection.delete("DELETE FROM #{connection.quote_table_name(table)}") }
      end
      reset_autoincrement
    end

    Rails.application.load_seed
  end

  def self.connection = ActiveRecord::Base.connection

  # Both the wipe and the sequence reset run off this list, so a kept table
  # keeps its ids as well as its rows.
  def self.tables = connection.tables - PROTECTED_TABLES - CATALOGUE_TABLES

  # Without this the reseeded rows carry on from whatever id the wiped ones
  # reached: PostgreSQL keeps one sequence per table, and emptying the table
  # does not touch it.
  def self.reset_autoincrement
    tables.each { |table| connection.reset_pk_sequence!(table) }
  end
end
