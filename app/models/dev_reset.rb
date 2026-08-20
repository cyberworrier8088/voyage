# frozen_string_literal: true

# Wipes every row and reseeds, so a poked-at development copy can be put back
# to a known state without dropping to a terminal.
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

  def self.run!
    raise "Refusing to reset production." if Rails.env.production?

    # Before the rows go: a truncated attachments table would leave every
    # screenshot in storage/ with nothing pointing at it. Attachments first,
    # because `Blob#purge` on an attached blob swallows the foreign key error
    # and returns without touching the file.
    ActiveStorage::Attachment.find_each(&:purge)
    ActiveStorage::Blob.find_each(&:purge)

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

  def self.tables = connection.tables - PROTECTED_TABLES

  # SQLite keeps its autoincrement counters in a side table, so without this
  # the reseeded rows carry on from whatever id the wiped ones reached.
  def self.reset_autoincrement
    return unless connection.select_value(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sqlite_sequence'"
    )

    connection.delete("DELETE FROM sqlite_sequence")
  end
end
