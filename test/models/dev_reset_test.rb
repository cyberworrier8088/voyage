# frozen_string_literal: true

require "test_helper"

class DevResetTest < ActiveSupport::TestCase
  # The seeds print a summary on the way out, which is useful in a terminal and
  # noise in a test run.
  def run_reset
    capture_io { DevReset.run! }
  end

  # Minitest 6 dropped `stub` and there is no mocking gem here, so the one test
  # that needs one swaps the method itself and puts it back. Only safe on an
  # object that does not already define `name` on its own singleton class.
  # `remove_method` takes the definition away rather than uncovering an earlier
  # one.
  def with_method(object, name, replacement)
    object.define_singleton_method(name, &replacement)
    yield
  ensure
    object.singleton_class.remove_method(name)
  end

  test "it clears what was there and puts the seeded world back" do
    leftover = create_user(name: "Leftover", email: "leftover@example.com")
    create_project(user: leftover, title: "Something Half Finished")

    run_reset

    assert_nil User.find_by(email: "leftover@example.com")
    assert_nil Project.find_by(title: "Something Half Finished")

    # The seeds ran, rather than the reset merely emptying the place.
    assert User.exists?(email: "cornifer@example.com")
    assert Project.exists?(title: "Wayward Compass")
  end

  # Two resets in a row should give the same database, which they only do if
  # the id counters go back to the start as well.
  test "ids start again from the beginning" do
    10.times { create_user }

    run_reset
    first = User.order(:id).pluck(:id, :email)
    run_reset

    assert_equal first, User.order(:id).pluck(:id, :email)
    assert_equal 1, User.order(:id).first.id
  end

  # Deleting the attachment row is not deleting the file. Left alone, every
  # screenshot ever uploaded in development stays on disk forever.
  #
  # Asked of the storage service rather than of the disk, because a test runs
  # inside a transaction that never commits and so the upload itself never
  # happens: what is checkable here is that the key was handed to the service to
  # delete, which is the part a plain `DELETE FROM` would skip.
  test "it purges the uploads rather than orphaning them" do
    key = create_project(user: create_user).screenshot.key
    deleted = []

    with_method(ActiveStorage::Blob.service, :delete, ->(deleted_key) { deleted << deleted_key }) do
      run_reset
    end

    assert_includes deleted, key
    assert_not ActiveStorage::Blob.exists?(key: key)
  end

  # The catalogue arrived from the pricing spreadsheet as a one-off import that
  # the seeds do not repeat, so a reset that took it would take it for good.
  test "it keeps the prize catalogue and the ids it hands out" do
    buyer = create_user
    LedgerEntry.grant!(user: buyer, kind: :granted, coins: 1_000, reason: "Test funds")
    item = ShopItem.create!(name: "Pale Lurker Plush", tier: :small)
    item.shop_item_regions.create!(region: :usa, hours: 6)
    order = ShopOrder.place(user: buyer, item: item, region: "usa", quantity: 1)

    run_reset

    assert_equal item.id, ShopItem.find_by(name: "Pale Lurker Plush")&.id
    assert_equal 1, item.shop_item_regions.count

    # Only the catalogue stays: an order belongs to a user, and the users went.
    assert_not ShopOrder.exists?(order.id)
  end

  test "the schema is left where it was" do
    tables = ActiveRecord::Base.connection.tables

    run_reset

    assert_equal tables.sort, ActiveRecord::Base.connection.tables.sort
    assert_predicate ActiveRecord::Base.connection.select_value("SELECT COUNT(*) FROM schema_migrations"),
                     :positive?
  end

  # The route is development-only, so this guard should never fire. It is here
  # for the day somebody draws the route somewhere else.
  test "it refuses production outright" do
    create_user

    was = Rails.env
    Rails.env = "production"

    begin
      error = assert_raises(RuntimeError) { DevReset.run! }

      assert_match(/Refusing to reset production/, error.message)
    ensure
      Rails.env = was
    end

    assert_predicate User, :any? # and nothing was touched on the way to refusing
  end
end
