# frozen_string_literal: true

require "application_system_test_case"

class ReviewLapseTagsSystemTest < ApplicationSystemTestCase
  setup do
    maker = create_user(hackatime_user_id: "4821")
    @project = create_shipped_project(user: maker, hackatime_names: %w[alpha])
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 7 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    stub_lapse_project_timelapses([ [ "tl-art", "Drawing the tiles", 6 * 3600 ], [ "tl-hw", "Soldering", 3600 ] ]
      .map do |id, name, duration|
        { id: id, name: name, createdAt: 1.day.ago.to_f * 1000, visibility: "PUBLIC", duration: duration,
          playbackUrl: "https://cdn.lapse.example/#{id}.mp4", thumbnailUrl: nil,
          private: { hackatimeProject: "alpha" } }
      end)
    sign_in_as(create_reviewer)
  end

  test "a reviewer tags this ship's timelapses from the Lapses tab and sees the art cap" do
    visit review_project_path(@project)
    click_on "Lapses"
    assert_text "Tag 2 timelapses from this ship before approving."

    within(".review-lapses__item", text: "Drawing the tiles") { click_on "Art" }
    within(".review-lapses__item", text: "Soldering") { click_on "Hardware" }
    assert_no_text "from this ship before approving"
    assert_selector "button[aria-pressed=true]", text: "Art"
    screenshot "review_lapse_tags"

    visit review_project_path(@project)
    assert_selector "dt", text: "Art time"
    assert_text "6.0h (1.71h counted, 30% cap)"
    assert_text "5.71h"
    screenshot "review_art_time"
  end
end
