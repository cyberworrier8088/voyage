# frozen_string_literal: true

require "test_helper"

class AdminShopImportExportTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as create_user(admin: true)

    @lantern = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, gem_cost: 2, stock: 5,
                                description: "A small light.", fulfilment_instructions: "Post it.")
    @lantern.shop_item_regions.create!(region: :usa, hours: 4)
    @lantern.shop_item_regions.create!(region: :india, hours: 0, unavailable_reason: "BANNED — test")
    @lantern.shop_item_sources.create!(region: :usa, vendor: "Lantern Co", url: "https://lanterns.example/pocket")
    option = @lantern.shop_item_options.create!(name: "Colour", position: 1)
    option.shop_option_values.create!(label: "Brass", position: 1)
    option.shop_option_values.create!(label: "Iron", position: 2, available: false)
    @lantern.image.attach(io: file_fixture("screenshot.png").open, filename: "lantern.png", content_type: "image/png")
  end

  def import(data, replace_images: false)
    path = Rails.root.join("tmp/shop-import-#{SecureRandom.hex(4)}.json")
    path.write(data.is_a?(String) ? data : JSON.generate(data))
    post admin_shop_import_path, params: {
      import: { file: Rack::Test::UploadedFile.new(path, "application/json"), replace_images: replace_images ? "1" : "0" }
    }
  ensure
    path.delete
  end

  def exported
    get admin_shop_export_path
    assert_response :success
    assert_equal "application/json", response.media_type
    JSON.parse(response.body)
  end

  test "non-admins get a 404 from both pages" do
    sign_in_as create_reviewer

    get admin_shop_export_path
    assert_response :not_found
    get new_admin_shop_import_path
    assert_response :not_found
    import([ { "name" => "Smuggled" } ])
    assert_response :not_found
    assert_nil ShopItem.find_by(name: "Smuggled")
  end

  test "an export round-trips through the import, picture included" do
    data = exported
    File.write(Rails.root.join("tmp/screenshots/shop-export.json").tap { |p| p.dirname.mkpath }, JSON.pretty_generate(data))

    assert_equal ShopExport::FORMAT, data["format"]
    row = data["items"].find { |item| item["name"] == "Pocket Lantern" }
    assert_equal [ "fun", "micro", 2, 5, "Post it." ],
                 row.values_at("kind", "tier", "gem_cost", "stock", "fulfilment_instructions")
    assert_equal [ { "region" => "india", "hours" => 0, "unavailable_reason" => "BANNED — test" },
                   { "region" => "usa", "hours" => 4, "unavailable_reason" => nil } ], row["regions"]
    assert_equal [ { "region" => "usa", "vendor" => "Lantern Co", "url" => "https://lanterns.example/pocket" } ], row["sources"]
    assert_equal [ { "name" => "Colour", "position" => 1,
                     "values" => [ { "label" => "Brass", "available" => true, "position" => 1 },
                                   { "label" => "Iron", "available" => false, "position" => 2 } ] } ], row["options"]
    assert_match %r{\Ahttp://www\.example\.com/rails/active_storage/blobs/}, row["image"]

    stub_request(:get, row["image"]).to_return(body: file_fixture("screenshot.png").binread,
                                               headers: { "Content-Type" => "image/png" })
    @lantern.destroy!

    import(data)
    assert_redirected_to admin_shop_items_path
    follow_redirect!
    assert_select "body", text: /1 created, 0 updated, 1 picture downloaded/

    lantern = ShopItem.live.find_by!(name: "Pocket Lantern")
    assert_equal [ "fun", "micro", 2, 5, "A small light.", "Post it." ],
                 [ lantern.kind, lantern.tier, lantern.gem_cost, lantern.stock, lantern.description, lantern.fulfilment_instructions ]
    assert_equal({ "usa" => 4 }, lantern.shop_item_regions.select(&:available?).to_h { |r| [ r.region, r.hours ] })
    assert_equal "BANNED — test", lantern.region_row(:india).unavailable_reason
    assert_equal [ "Lantern Co" ], lantern.shop_item_sources.map(&:vendor)
    assert_equal [ [ "Brass", true ], [ "Iron", false ] ],
                 lantern.shop_item_options.first.shop_option_values.map { |v| [ v.label, v.available ] }
    assert lantern.image.attached?
    assert_equal "image/png", lantern.image.content_type
    assert_equal 1, AdminAction.where(action: "shop_item.created").count
  end

  test "importing a known name updates it, replaces the lists given and keeps its picture" do
    import([ { "name" => "Pocket Lantern", "description" => "A brighter light.", "stock" => nil,
               "regions" => [ { "region" => "uk", "hours" => 6 } ],
               "image" => "https://images.example/lantern.png" } ])

    follow_redirect!
    assert_select "body", text: /0 created, 1 updated, 0 pictures downloaded/
    @lantern.reload
    assert_equal [ "A brighter light.", nil, [ "uk" ], [ "Lantern Co" ], [ "Colour" ] ],
                 [ @lantern.description, @lantern.stock, @lantern.shop_item_regions.map(&:region),
                   @lantern.shop_item_sources.map(&:vendor), @lantern.shop_item_options.map(&:name) ]
    assert_equal "lantern.png", @lantern.image.filename.to_s
    assert_not_requested :get, "https://images.example/lantern.png"

    diff = @lantern.shop_item_versions.first.diff
    assert_equal "A brighter light.", diff.dig("description", 1)
    assert_equal({ "from" => 2, "to" => 1 }, diff["regions"])
  end

  test "replace pictures downloads over the one on the item and reports a bad image without failing" do
    stub_request(:get, "https://images.example/lantern.jpg").to_return(body: file_fixture("screenshot.png").binread,
                                                                       headers: { "Content-Type" => "image/jpeg" })
    stub_request(:get, "https://images.example/missing.png").to_return(status: 404, body: "gone")

    import([ { "name" => "Pocket Lantern", "image" => "https://images.example/lantern.jpg" },
             { "name" => "Tin Whistle", "tier" => "small", "kind" => "fun", "image" => "https://images.example/missing.png" } ],
           replace_images: true)

    follow_redirect!
    assert_select "body", text: /1 created, 1 updated, 1 picture downloaded. 1 picture skipped: Tin Whistle \(HTTP 404\)/
    assert_equal "pocket-lantern.png", @lantern.reload.image.filename.to_s
    assert_not ShopItem.find_by!(name: "Tin Whistle").image.attached?
  end

  test "one bad item stops the whole import and names it" do
    import([ { "name" => "Tin Whistle", "tier" => "small", "kind" => "fun" },
             { "name" => "Pocket Lantern", "colour" => "red" },
             { "name" => "Broken", "tier" => "gigantic" },
             { "name" => "Tin Whistle" } ])

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Pocket Lantern has unknown field: colour/
    assert_select "[role=alert]", text: /Broken: Tier is not included/
    assert_select "[role=alert]", text: /Tin Whistle appears 2 times/
    assert_nil ShopItem.find_by(name: "Tin Whistle")
    assert_equal "A small light.", @lantern.reload.description
    File.write(Rails.root.join("tmp/screenshots/shop-import-errors.html").tap { |p| p.dirname.mkpath }, response.body)
  end

  test "a bad region row rolls back every item in the file" do
    import([ { "name" => "Tin Whistle", "tier" => "small", "kind" => "fun" },
             { "name" => "Pocket Lantern", "regions" => [ { "region" => "mars", "hours" => 2 } ] } ])

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Pocket Lantern: shop item region region is not included/
    assert_nil ShopItem.find_by(name: "Tin Whistle")
    assert_equal 2, @lantern.shop_item_regions.count
  end

  test "a file that isn't JSON or isn't a list is refused" do
    import("{not json")
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /isn't valid JSON/

    import({ "items" => "nope" })
    assert_select "[role=alert]", text: /must be a list of items/

    post admin_shop_import_path, params: { import: { file: "" } }
    assert_select "[role=alert]", text: /Choose a JSON file/
  end
end
