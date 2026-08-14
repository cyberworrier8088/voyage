# frozen_string_literal: true

# Wipes every row in the database and runs the seeds again, so a development
# copy that has been poked at for an hour can be put back to a known state
# without dropping to a terminal.
#
# The wipe is `DELETE FROM` rather than `db:drop db:create db:schema:load`,
# because this runs inside a live request: dropping the file out from under the
# connection pool would take the server with it. The schema is untouched, which
# is the right trade — this is for clearing data, not for replaying migrations.
#
# Reachable from the settings panel in development only (see the route), and
# refuses production the way db/seeds.rb does, so the guard survives somebody
# later drawing the route somewhere else.
module DevReset
  # Rails' own bookkeeping. Clearing `schema_migrations` would leave the app
  # convinced no migration had ever run.
  PROTECTED_TABLES = %w[schema_migrations ar_internal_metadata].freeze

  def self.run!
    raise "Refusing to reset production." if Rails.env.production?

    # Before the rows go, because purging is what deletes the file behind a
    # blob; a truncated attachments table would leave every screenshot ever
    # uploaded sitting in storage/ with nothing pointing at it.
    #
    # Attachments first and blobs second, and not the other way round: a blob
    # that is still attached cannot be destroyed, and `Blob#purge` swallows the
    # foreign key error and returns without touching the file.
    ActiveStorage::Attachment.find_each(&:purge)
    ActiveStorage::Blob.find_each(&:purge)

    connection.transaction do
      tables.each { |table| connection.delete("DELETE FROM #{connection.quote_table_name(table)}") }
      reset_autoincrement
    end

    # Same entry point as `bin/rails db:seed`, so there is one seed file and no
    # second definition of what a fresh database looks like.
    Rails.application.load_seed
  end

  def self.connection = ActiveRecord::Base.connection

  def self.tables = connection.tables - PROTECTED_TABLES

  # SQLite keeps its autoincrement counters in a side table rather than in the
  # tables themselves, so without this the reseeded rows carry on from whatever
  # id the wiped ones had reached. Ids matching between two fresh databases is
  # the whole point of a reset.
  def self.reset_autoincrement
    return unless connection.select_value(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sqlite_sequence'"
    )

    connection.delete("DELETE FROM sqlite_sequence")
  end
end
