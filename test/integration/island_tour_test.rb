# frozen_string_literal: true

require "test_helper"

class IslandTourTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer", tour_seen_at: nil, address_line_1: "1 Crossroads Way", country: "US")
    create_published_campaign
    create_tutorial_reward
    create_tutorial_project(@user)
    sign_in_as(@user)
  end

  test "finishing the tutorial points at the first island once" do
    post skip_tutorial_stickers_shop_path
    assert_redirected_to overview_path
    assert_equal User::TUTORIAL_DONE_NOTICE, flash[:notice]

    get overview_path

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/island_tour.html"), response.body)

    steps = JSON.parse(css_select("[data-controller='tour']").sole["data-tour-steps-value"])
    assert_equal "Your first island", steps.sole["title"]
    assert_select steps.sole["target"], minimum: 1
    assert_select "[data-controller='tour'][data-tour-seen-url-value='']"

    get overview_path
    assert_select "[data-controller='tour']", count: 0
  end
end
