# frozen_string_literal: true

require "test_helper"

class ReviewLapsesTest < ActionDispatch::IntegrationTest
  LAPSE_URL = "https://api.lapse.hackclub.com/api/hackatime/timelapsesForProject"

  setup do
    @maker = create_user(username: "bramric", hackatime_user_id: "4821")
    @project = create_shipped_project(user: @maker, hackatime_names: %w[alpha])
    @reviewer = create_reviewer
  end

  test "the review page has a Lapses tab that loads the timelapses lazily" do
    sign_in_as @reviewer
    get review_project_path(@project)

    assert_select ".review-reviews [role=tab]", text: "Lapses"
    assert_select "turbo-frame#review_lapses[src=?][loading=lazy]", review_project_lapses_path(@project)
  end

  test "a reviewer sees each timelapse with a player and a link to Lapse" do
    stub_request(:get, LAPSE_URL).with(query: { hackatimeUserId: "4821", projectKey: "alpha" })
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { ok: true, data: { count: 2, timelapses: [
                   { id: "tl-1", name: "Compass rose", createdAt: 1.day.ago.to_f * 1000, visibility: "PUBLIC",
                     duration: 754, playbackUrl: "https://cdn.lapse.example/tl-1.mp4",
                     thumbnailUrl: "https://cdn.lapse.example/tl-1.jpg" },
                   { id: "tl-2", name: "Firmware", createdAt: 2.hours.ago.to_f * 1000, visibility: "UNLISTED",
                     duration: 120, playbackUrl: nil, thumbnailUrl: nil }
                 ] } }.to_json)
    sign_in_as @reviewer

    get review_project_lapses_path(@project)

    assert_response :success
    assert_select "turbo-frame#review_lapses"
    assert_select ".review-lapses__item", count: 2
    assert_select "video[src=?][poster=?]", "https://cdn.lapse.example/tl-1.mp4", "https://cdn.lapse.example/tl-1.jpg"
    assert_select "a[href=?]", "https://lapse.hackclub.com/timelapse/tl-1", text: /Open on Lapse/
    assert_select ".review-lapses__pending", text: /Still processing/
    assert_select ".review-lapses__item:first-child", text: /Firmware/
  end

  test "no Hackatime id, no linked projects, and a Lapse outage each say so" do
    sign_in_as @reviewer

    @maker.update!(hackatime_user_id: nil)
    get review_project_lapses_path(@project)
    assert_select "turbo-frame#review_lapses", text: /has not connected one/

    @maker.update!(hackatime_user_id: "4821")
    stub_request(:get, LAPSE_URL).with(query: hash_including({})).to_return(status: 502, body: "down")
    get review_project_lapses_path(@project)
    assert_select "turbo-frame#review_lapses", text: /Lapse could not be reached/

    @project.hackatime_links.delete_all
    get review_project_lapses_path(@project)
    assert_select "turbo-frame#review_lapses", text: /No Hackatime projects are linked/
  end
end
