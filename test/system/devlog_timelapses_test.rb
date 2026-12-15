# frozen_string_literal: true

require "application_system_test_case"

class DevlogTimelapsesSystemTest < ApplicationSystemTestCase
  MINE_URL = "https://api.lapse.hackclub.com/api/timelapse/myPublishedTimelapses"
  THUMB = "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='160' height='90'>" \
          "<rect width='160' height='90' fill='%23557'/></svg>"

  setup do
    @maker = create_user(hackatime_user_id: "4821", lapse_access_token: "lp_token",
                         lapse_token_expires_at: 1.day.from_now)
    @project = create_project(user: @maker, hackatime_names: %w[thing])
    @project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    rows = [
      [ "tl-ok", "Encoder wiring", "thing", "PUBLIC" ], [ "tl-case", "Case print", "thing", "PUBLIC" ],
      [ "tl-unsynced", "Sketching the case", nil, "PUBLIC" ], [ "tl-unlisted", "Bench test", "thing", "UNLISTED" ]
    ].each_with_index.map do |(id, name, project, visibility), i|
      { id: id, name: name, createdAt: (Time.zone.local(2026, 12, 3, 10) + i.days).to_f * 1000,
        visibility: visibility, duration: 754 + i * 600, playbackUrl: "https://cdn.lapse.example/#{id}.mp4",
        thumbnailUrl: THUMB, private: { hackatimeProject: project } }
    end
    stub_request(:get, MINE_URL).with(query: hash_including({}))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { ok: true, data: { timelapses: rows, nextCursor: nil } }.to_json)
    sign_in_as(@maker)
  end

  test "a member picks timelapses, reads the warning, and posts them on a devlog" do
    visit project_path(@project)
    find("#devlog_body").fill_in with: "Soldered the rotary encoder and got the firmware reading it cleanly."
    click_button "Lapse", exact: true
    click_on "Choose"
    check "Encoder wiring", allow_label_click: true
    check "Case print", allow_label_click: true
    screenshot "lapse_picker_choose"

    click_on "Next"
    assert_text "Other voyagers will see"
    click_on "Attach"
    assert_text "Choose art, hardware or other for each timelapse."
    within("[data-lapse-id='tl-ok']") { choose "Hardware", allow_label_click: true }
    within("[data-lapse-id='tl-case']") { choose "Art", allow_label_click: true }
    screenshot "lapse_picker_warning"

    click_on "Attach"
    assert_selector ".lapse-chip", count: 2
    screenshot "lapse_picker_chosen"

    click_on "Post devlog"
    assert_selector ".devlog-media--grid .lapse-card__media", count: 2
    assert_selector ".devlog-media .lapse-pill", text: "3 Dec 2026"
    scroll_to find(".devlog-media--grid"), align: :center
    screenshot "feed/project-page-timelapses"
    assert_equal %w[tl-case tl-ok], Devlog.last.timelapses.map(&:lapse_id).sort
    assert_equal({ "tl-case" => "art", "tl-ok" => "hardware" }, LapseClassification.pluck(:lapse_id, :kind).to_h)
  end

  test "attached timelapses are saved in the draft and are still chosen after a reload" do
    visit project_path(@project)
    click_button "Lapse", exact: true
    click_on "Choose"
    check "Encoder wiring", allow_label_click: true
    click_on "Next"
    within("[data-lapse-id='tl-ok']") { choose "Other", allow_label_click: true }
    click_on "Attach"
    assert_selector ".lapse-chip", count: 1
    assert eventually { @project.reload_devlog_draft&.lapse_kinds == { "tl-ok" => "other" } },
           "the draft never saved the timelapse and its kind"

    visit project_path(@project)
    assert_selector ".lapse-chip", text: "Encoder wiring"
    scroll_to find(".lapse-chip"), align: :center
    screenshot "lapse_draft_after_reload"

    find("#devlog_body").fill_in with: "Soldered the rotary encoder and got the firmware reading it cleanly."
    click_on "Post devlog"
    assert_selector ".devlog-media .lapse-card__media", count: 1
    assert_equal %w[tl-ok], Devlog.last.timelapses.map(&:lapse_id)
    assert_equal "other", LapseClassification.find_by!(lapse_id: "tl-ok").kind
    assert_nil @project.reload_devlog_draft
  end

  test "closing the picker without attaching keeps the earlier choice" do
    visit project_path(@project)
    click_button "Lapse", exact: true
    click_on "Choose"
    check "Encoder wiring", allow_label_click: true
    find("dialog#lapse-picker").send_keys(:escape)

    assert_no_selector ".lapse-chip"
    click_on "Choose"
    assert_not find("input[value='tl-ok']", visible: :all).checked?
  end
end
