# frozen_string_literal: true

require "test_helper"

class DevlogTimelapsesTest < ActionDispatch::IntegrationTest
  MINE_URL = "https://api.lapse.hackclub.com/api/timelapse/myPublishedTimelapses"
  QUERY_URL = "https://api.lapse.hackclub.com/api/timelapse/query"

  setup do
    @user = create_user(hackatime_user_id: "4821", lapse_access_token: "lp_token",
                        lapse_token_expires_at: 1.day.from_now)
    @project = create_project(user: @user, hackatime_names: %w[thing])
    @project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_as(@user)
  end

  def short_date(time) = time.to_date.strftime("%-d %b %Y")

  def body = "Soldered the rotary encoder and got the firmware reading it without bouncing."

  def lapse_row(id, name, project: "thing", visibility: "PUBLIC", processed: true, at: 2.hours.ago)
    { id: id, name: name, createdAt: at.to_f * 1000, visibility: visibility, duration: 754,
      playbackUrl: ("https://cdn.lapse.example/#{id}.mp4" if processed),
      thumbnailUrl: ("https://cdn.lapse.example/#{id}.jpg" if processed),
      private: { hackatimeProject: project } }
  end

  def stub_mine(rows)
    stub_request(:get, MINE_URL).with(query: hash_including({}))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { ok: true, data: { timelapses: rows, nextCursor: nil } }.to_json)
  end

  def attach(devlog, id, **attrs)
    DevlogTimelapse.create!({ devlog: devlog, lapse_id: id, name: id, hackatime_project: "thing",
                              playback_url: "https://cdn.lapse.example/#{id}.mp4",
                              thumbnail_url: "https://cdn.lapse.example/#{id}.jpg",
                              duration: 754, recorded_at: Time.zone.local(2026, 12, 3, 10) }.merge(attrs))
  end

  def save_artifact(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/#{name}.html"), response.body)
  end

  test "the picker lists this project's timelapses and explains the ones that can't be chosen" do
    other = create_project(user: @user, hackatime_names: %w[other])
    attach(create_devlog(other), "tl-taken", hackatime_project: "other")
    @user.update!(hackatime_start_on: 30.days.ago.to_date)
    stub_mine([
      lapse_row("tl-ok", "Encoder wiring"),
      lapse_row("tl-unsynced", "Sketching the case", project: nil),
      lapse_row("tl-unlisted", "Private bench test", visibility: "UNLISTED"),
      lapse_row("tl-processing", "Still rendering", processed: false),
      lapse_row("tl-elsewhere", "Another project", project: "other"),
      lapse_row("tl-failed", "Broken", visibility: "FAILED_PROCESSING"),
      lapse_row("tl-taken", "Already used", project: "other"),
      lapse_row("tl-early", "Before the start date", at: 60.days.ago),
      lapse_row("tl-early-unsynced", "Old and unsynced", project: nil, at: 60.days.ago)
    ])

    get project_lapse_timelapses_path(@project)

    assert_response :success
    save_artifact("lapse_picker")
    assert_select "turbo-frame#lapse_timelapses"
    assert_select "input[name='devlog[lapse_ids][]'][value='tl-ok']:not([disabled])"
    assert_select ".lapse-pick__item", count: 4
    assert_select ".lapse-pick__item--blocked", count: 3
    assert_select ".lapse-pick__item--blocked input", count: 0
    assert_select ".lapse-pick__blocker", text: "Not synced"
    assert_select ".lapse-pick__blocker", text: "Not public"
    assert_select ".lapse-pick__blocker", text: "Processing"
    assert_select "[data-lapse-picker-target='choose'] > p",
                  text: /synced to thing on Lapse and recorded since #{short_date(30.days.ago)}\.\s+1 timelapse is synced to another Hackatime project\./
    assert_select "[data-lapse-picker-target='warn']", text: /Other voyagers will see/
    assert_select ".lapse-pill", text: short_date(2.hours.ago)
  end

  test "a project with no Hackatime project asks for one without calling Lapse" do
    project = create_project(user: @user, hackatime_names: [])

    get project_lapse_timelapses_path(project)

    assert_response :success
    save_artifact("lapse_picker_no_hackatime_project")
    assert_select "turbo-frame#lapse_timelapses a[href='#{edit_project_path(project)}'][target='_blank']", text: "Link"
    assert_select "input[name='devlog[lapse_ids][]']", count: 0
    assert_not_requested :get, MINE_URL, query: hash_including({})
  end

  test "attached timelapses show on the devlog with their date" do
    stub_mine([ lapse_row("tl-ok", "Encoder wiring", at: Time.zone.local(2026, 12, 3, 10)),
                lapse_row("tl-two", "Case print", at: Time.zone.local(2026, 12, 4, 10)) ])

    assert_difference({ "Devlog.count" => 1, "DevlogTimelapse.count" => 2 }) do
      post project_devlogs_path(@project), params: { devlog: { body: body, lapse_ids: [ "", "tl-ok", "tl-two" ],
                                                               lapse_kinds: { "tl-ok" => "hardware", "tl-two" => "other" } } }
    end
    follow_redirect!

    save_artifact("devlog_with_timelapses")
    assert_select ".devlog-media--grid .lapse-card__media", count: 2
    assert_select ".devlog-media .lapse-card__video[src='https://cdn.lapse.example/tl-ok.mp4']"
    assert_select ".devlog-media .lapse-pill", text: "3 Dec 2026"
    assert_select ".devlog-media a[href='https://lapse.hackclub.com/timelapse/tl-two']", text: "Case print"
    policy = response.headers["Content-Security-Policy"]
    %w[img-src media-src].each do |directive|
      assert_match %r{#{directive} [^;]*https://lookout\.hackclub-assets\.com}, policy
    end
  end

  test "a timelapse that can't be chosen is refused and nothing is posted" do
    stub_mine([ lapse_row("tl-unlisted", "Private bench test", visibility: "UNLISTED") ])

    [ "tl-unlisted", "tl-made-up" ].each do |id|
      assert_no_difference [ "Devlog.count", "DevlogTimelapse.count" ] do
        post project_devlogs_path(@project), params: { devlog: { body: body, lapse_ids: [ id ] } }
      end
      assert_response :unprocessable_content
      assert_select "textarea[name='devlog[body]']", text: /rotary encoder/
      assert_match "go on this devlog", response.body
    end
  end

  test "without Lapse connected the picker offers to connect and ids are refused" do
    @user.update!(lapse_access_token: nil, lapse_token_expires_at: nil)

    get project_lapse_timelapses_path(@project)
    assert_select "turbo-frame#lapse_timelapses button", text: "Connect"

    get project_path(@project)
    assert_select "form#lapse_connect_devlog"

    assert_no_difference "Devlog.count" do
      post project_devlogs_path(@project), params: { devlog: { body: body, lapse_ids: [ "tl-ok" ] } }
    end
    assert_match "Connect Lapse again", response.body
  end

  test "editing keeps timelapses unless the picker sent a new list" do
    devlog = create_devlog(@project)
    attach(devlog, "tl-ok")
    @user.update!(hackatime_start_on: Date.current)
    stub_mine([ lapse_row("tl-ok", "Encoder wiring", at: 3.days.ago) ])

    get project_lapse_timelapses_path(@project, devlog_id: devlog.id, selected: [ "tl-ok" ])
    assert_select "input[value='tl-ok'][checked]:not([disabled])"

    patch project_devlog_path(@project, devlog), params: { devlog: { body: devlog.body } }
    assert_equal [ "tl-ok" ], devlog.timelapses.reload.map(&:lapse_id)
    assert_not devlog.reload.edited?

    patch project_devlog_path(@project, devlog), params: { devlog: { body: devlog.body, lapse_ids: [ "" ] } }
    assert_empty devlog.timelapses.reload
    assert devlog.reload.edited?
  end

  test "reviewers see attached timelapses on the devlog and in the Lapses tab" do
    devlog = create_devlog(@project)
    attach(devlog, "tl-ok")
    @project.ship!(actor: @user)
    stub_request(:get, "https://api.lapse.hackclub.com/api/hackatime/timelapsesForProject")
      .with(query: hash_including({}))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { ok: true, data: { timelapses: [
                   lapse_row("tl-ok", "Encoder wiring"), lapse_row("tl-loose", "Not shown anywhere")
                 ] } }.to_json)
    sign_in_as(create_reviewer)

    get review_project_lapses_path(@project)
    save_artifact("review_lapses_tab")
    assert_select ".review-lapses__item", text: /Encoder wiring.*On the devlog from #{short_date(devlog.created_at)}/m
    assert_select ".review-lapses__item", text: /Not shown anywhere.*Not on a devlog/m

    get review_project_path(@project)
    assert_select ".devlog-media .lapse-card__video[src='https://cdn.lapse.example/tl-ok.mp4']"
  end

  test "the hourly refresh follows edits on Lapse and marks removed timelapses" do
    devlog = create_devlog(@project)
    edited = attach(devlog, "tl-edited")
    hidden = attach(devlog, "tl-hidden")
    deleted = attach(devlog, "tl-deleted")
    respond = ->(id, payload) {
      stub_request(:get, QUERY_URL).with(query: { id: id })
        .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: payload.to_json)
    }
    respond.call("tl-edited", { ok: true, data: { timelapse: lapse_row("tl-edited", "Trimmed").merge(
      playbackUrl: "https://cdn.lapse.example/tl-edited-v2.mp4") } })
    respond.call("tl-hidden", { ok: true, data: { timelapse: lapse_row("tl-hidden", "x", visibility: "UNLISTED") } })
    respond.call("tl-deleted", { ok: false, error: "NOT_FOUND", message: "Couldn't find that timelapse!" })

    RefreshDevlogTimelapsesJob.perform_now

    assert_equal "https://cdn.lapse.example/tl-edited-v2.mp4", edited.reload.playback_url
    assert_equal "Trimmed", edited.name
    assert_not hidden.reload.available?
    assert_not deleted.reload.available?

    get project_path(@project)
    assert_select ".lapse-card__gone", text: /No longer on Lapse/, count: 2
  end
end
