# frozen_string_literal: true

require "test_helper"

class DevResetTest < ActiveSupport::TestCase
  def run_reset
    capture_io { DevReset.run! }
  end

  # No mocking gem here (Minitest 6 dropped `stub`), so swap the method and restore it.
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

    assert User.exists?(email: "cornifer@example.com")
    assert Project.exists?(title: "Wayward Compass")
  end

  test "ids start again from the beginning" do
    10.times { create_user }

    run_reset
    first = User.order(:id).pluck(:id, :email)
    run_reset

    assert_equal first, User.order(:id).pluck(:id, :email)
    assert_equal 1, User.order(:id).first.id
  end

  # Checks the storage service was asked to delete the key, not the disk
  # itself: the test transaction never commits, so the upload never really happens.
  test "it purges the uploads rather than orphaning them" do
    key = create_project(user: create_user).screenshot.key
    deleted = []

    with_method(ActiveStorage::Blob.service, :delete, ->(deleted_key) { deleted << deleted_key }) do
      run_reset
    end

    assert_includes deleted, key
    assert_not ActiveStorage::Blob.exists?(key: key)
  end

  test "it keeps the prize catalogue and the ids it hands out" do
    buyer = create_user
    LedgerEntry.grant!(user: buyer, kind: :granted, coins: 1_000, reason: "Test funds")
    item = ShopItem.create!(name: "Pale Lurker Plush", tier: :small)
    item.shop_item_regions.create!(region: :usa, hours: 6)
    order = ShopOrder.place(user: buyer, item: item, region: "usa", quantity: 1)

    run_reset

    assert_equal item.id, ShopItem.find_by(name: "Pale Lurker Plush")&.id
    assert_equal 1, item.shop_item_regions.count

    assert_not ShopOrder.exists?(order.id)
  end

  test "it keeps the guides and forgets who last edited them" do
    author = create_user
    doc = Doc.create!(title: "Shipping a project", heading: "Basics", body: "Press ship.", published: true,
                      updated_by: author)

    run_reset

    assert_equal doc.id, Doc.find_by(slug: "shipping-a-project")&.id
    assert_nil doc.reload.updated_by_id
  end

  test "the schema is left where it was" do
    tables = ActiveRecord::Base.connection.tables

    run_reset

    assert_equal tables.sort, ActiveRecord::Base.connection.tables.sort
    assert_predicate ActiveRecord::Base.connection.select_value("SELECT COUNT(*) FROM schema_migrations"),
                     :positive?
  end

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

    assert_predicate User, :any?
  end
end
