# frozen_string_literal: true

require "test_helper"

class IslandTourTest < ActionDispatch::IntegrationTest
  test "finishing the tutorial points at the first island until the step is dismissed" do
    user = create_user(name: "Cornifer", tour_seen_at: nil, island_tour_seen_at: nil,
                       address_line_1: "1 Crossroads Way", country: "US")
    create_published_campaign
    create_tutorial_reward
    create_tutorial_project(user)
    sign_in_as(user)

    post skip_tutorial_stickers_shop_path
    assert_redirected_to overview_path
    assert_equal User::TUTORIAL_DONE_NOTICE, flash[:notice]

    2.times do
      get overview_path
      assert_island_step
    end
    save "island_tour"

    post tour_path(key: :island)
    assert_not_nil user.reload.island_tour_seen_at

    get overview_path
    assert_select "[data-controller='tour']", count: 0
  end

  test "a member who toured earlier and never joined a campaign sees the step on the map" do
    user = create_user(name: "Quirrel", tour_seen_at: 2.weeks.ago, island_tour_seen_at: nil)
    campaign = create_published_campaign
    sign_in_as(user)

    get map_region_path(campaign.region_id)
    assert_select "[data-controller='tour']", count: 0

    get overview_path
    assert_island_step
    save "island_tour_returning_member"

    post campaign_enrollments_path, params: { campaign_id: campaign.id }
    get overview_path
    assert_select "[data-controller='tour']", count: 0
  end

  test "a member who can't start a campaign gets no island step" do
    create_published_campaign
    sign_in_as(create_user(aged_out: true, island_tour_seen_at: nil))

    get overview_path

    assert_select "[data-controller='tour']", count: 0
  end

  private

  def assert_island_step
    tour = css_select("[data-controller='tour']").sole
    step = JSON.parse(tour["data-tour-steps-value"]).sole
    assert_equal "Your first island", step["title"]
    assert_select step["target"], minimum: 1
    assert_equal tour_path(key: :island), tour["data-tour-seen-url-value"]
  end

  def save(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/#{name}.html"), response.body)
  end
end
