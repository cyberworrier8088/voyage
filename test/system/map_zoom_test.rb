require "application_system_test_case"

class MapZoomTest < ApplicationSystemTestCase
  setup do
    @campaign = create_published_campaign(region_id: 1)
    @user = create_user(username: "bramric")
    sign_in_as @user
    page.driver.browser.manage.window.resize_to(1280, 800)
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "a region zooms in with its panel and reactions, and Escape walks back out" do
    visit "/map/#{@campaign.region_id}"
    assert_selector ".map-panel", visible: :visible
    assert_selector ".emote-bar", visible: :visible
    assert_selector "svg.overview__stage-svg:not([viewBox='#{WorldMap::VIEW_BOX}'])"
    assert_no_selector ".map-panel__close"

    send_keys :escape
    assert_no_selector ".map-panel", visible: :visible
    assert_equal "/home", URI(current_url).request_uri
    assert_equal WorldMap::VIEW_BOX, page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')")
    assert_selector "image.map-art", count: WorldMap::STATES.size + 1, visible: :all
    screenshot "map-art"

    page.execute_script("document.querySelector('a.map-region:not(.map-region--locked)').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))")
    assert_selector ".map-panel", visible: :visible
    assert_match(%r{/map/1\z}, current_url)
    send_keys :escape
    assert_no_selector ".map-panel", visible: :visible
    send_keys :escape
    assert_selector ".overview--explored"
    assert_selector ".emote-bar", visible: :visible
  end

  test "a forked campaign's map trail splits into its paths and joins again" do
    campaign = Campaign.create!(region_id: 2, title: "The Fork", description: "Two roads.",
                                badge_name: "Forker", badge_glyph: "⚑",
                                paths_attributes: [ { key: "low", position: 1, name: "The low road" },
                                                    { key: "high", position: 2, name: "The high road" } ])
    low, high = campaign.paths.to_a
    campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship first")
    campaign.steps.create!(position: 2, kind: :ship_project, descriptor: "Ship low", path: low)
    campaign.steps.create!(position: 3, kind: :write_devlogs, descriptor: "Write low", path: low)
    campaign.steps.create!(position: 4, kind: :ship_project, descriptor: "Ship high", path: high)
    campaign.steps.create!(position: 5, kind: :write_devlogs, descriptor: "Write it up")
    campaign.update!(reward_item: @campaign.reward_item)
    assert campaign.publish!

    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit "/map/2"
    within(".map-trail-frame[data-region='2']") do
      assert_selector ".map-trail__node", count: 6
      assert_selector ".map-trail__path line", count: 6, visible: :all
      assert_selector ".map-trail__node[aria-label='Step 2: Ship high, on The high road'] svg.icon"
      assert_selector ".map-trail__node[aria-label='Step 4: Write it up']"
    end
    nodes = all(".map-trail-frame[data-region='2'] .map-trail__node").to_h { |n| [ n["data-trail-index"], n.rect ] }
    shipped_low = nodes[campaign.steps.find_by!(descriptor: "Ship low").id.to_s]
    shipped_high = nodes[campaign.steps.find_by!(descriptor: "Ship high").id.to_s]
    assert_operator (shipped_low.y - shipped_high.y).abs, :>, 20
    covered = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".map-trail-frame[data-region='2'] .map-trail__node")].filter((node) => {
        const r = node.getBoundingClientRect()
        return !node.contains(document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2))
      }).map((node) => node.getAttribute("aria-label"))
    JS
    assert_empty covered, "trail stops hidden behind the panel"
    screenshot "map-trail-fork"
    page.driver.browser.manage.window.resize_to(1280, 800)

    CampaignEnrollment.create!(user: @user, campaign: campaign, started_at: Time.current, status: :active)
    CampaignEnrollment.create!(user: create_user(username: "wren"), campaign: campaign, started_at: Time.current, status: :active)
    visit "/map/2"
    assert_selector ".map-panel[data-region='2'] .campaign-steps__item--current .campaign-steps__detail",
                    text: "2 voyagers are on this step."
    first_step = find(".map-trail-frame[data-region='2'] .map-trail__node--current.map-trail__node--here")
    walk = find(".map-walk[data-walk-region-value='2']", visible: :all)
    assert_in_delta first_step["data-map-x"].to_f, walk["data-walk-x"].to_f, 0.1
    assert_in_delta first_step["data-map-y"].to_f, walk["data-walk-y"].to_f, 0.1
    assert_no_selector ".map-walk--active", visible: :all
    page.execute_script("document.querySelector('.map-walk[data-walk-region-value=\"2\"] .map-walk__ground').dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: 200, clientY: 400 }))")
    assert_in_delta first_step["data-map-x"].to_f, walk["data-walk-x"].to_f, 0.1
    screenshot "map-voyager-pinned"
    within(".map-panel[data-region='2']") do
      assert_selector ".campaign-steps__item--current .campaign-steps__here", text: "You're here"
      assert_selector ".campaign-tree__node--current .campaign-tree__token"
      assert_selector ".campaign-tree__path", text: "The low road"
      assert_selector ".campaign-tree__node .campaign-tree__label", text: "Write low"
      write_low = find(".campaign-tree__node[aria-label*='Write low']").rect
      rejoined = find(".campaign-tree__node[aria-label='Write it up']").rect
      assert_operator rejoined.y, :>, write_low.y + write_low.height, "the paths rejoin below the longer path"
      screenshot "campaign-panel-fork"

      find(".campaign-tree__node[aria-label*='Ship high']").click
      assert_selector ".campaign-steps__item--open", text: "Ship high"
      assert_no_selector ".campaign-steps__item--current", text: "Ship first"
      assert_no_text "Nobody is on this step yet."
    end
    screenshot "campaign-panel-selected"
  end

  test "clicking a campaign tree node opens that step's details next to the tree" do
    visit "/map/#{@campaign.region_id}"
    node = find(".campaign-tree__node", match: :first)
    node.click
    assert_selector ".campaign-steps__item--open", visible: :visible
    assert_equal "true", node["aria-pressed"]

    tree = find(".campaign-panel__tree").rect
    info = find(".campaign-panel__info").rect
    assert_operator tree.x, :>=, info.x + info.width
    assert_operator tree.y + tree.height, :<=, page.evaluate_script("window.innerHeight")
    screenshot "campaign-panel-columns"
  end

  test "the campaign tree matches the info column's height and scrolls when it is longer" do
    campaign = Campaign.create!(region_id: 2, title: "The Long Road", description: "Many steps.",
                                badge_name: "Walker", badge_glyph: "⚑")
    14.times { |i| campaign.steps.create!(position: i + 1, kind: :ship_project, descriptor: "Ship #{i + 1}") }
    campaign.update!(reward_item: @campaign.reward_item)
    assert campaign.publish!

    visit "/map/2"
    within(".map-panel[data-region='2']") do
      tree = find(".campaign-panel__tree")
      info = find(".campaign-panel__info")
      assert_in_delta info.rect.height, tree.rect.height, 1
      assert page.evaluate_script("document.querySelector(\".map-panel[data-region='2'] .campaign-panel__tree\").scrollHeight") >
             tree.rect.height
    end
    screenshot "campaign-panel-long-tree"
  end
end
