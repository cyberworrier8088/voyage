# frozen_string_literal: true

require "test_helper"

class ArtTimeCapTest < ActionDispatch::IntegrationTest
  MINE_URL = "https://api.lapse.hackclub.com/api/timelapse/myPublishedTimelapses"

  setup do
    @maker = create_user(username: "bramric", hackatime_user_id: "4821", lapse_access_token: "lp_token",
                         lapse_token_expires_at: 1.day.from_now)
    @project = create_shipped_project(user: @maker, hackatime_names: %w[alpha])
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 7 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    @window = @project.current_ship_snapshot.window
    @reviewer = create_reviewer
  end

  def lapse_row(id, name, duration:, at: @window.begin + 1.hour)
    { id: id, name: name, createdAt: at.to_f * 1000, visibility: "PUBLIC", duration: duration,
      playbackUrl: "https://cdn.lapse.example/#{id}.mp4", thumbnailUrl: "https://cdn.lapse.example/#{id}.jpg",
      private: { hackatimeProject: "alpha" } }
  end

  def approve(**fields)
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "approve", message: "Approved.", justification: "Commits check out.",
                         technical_features: "A sprite editor." }.merge(fields)
    }
  end

  def save_artifact(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/#{name}.html"), response.body)
  end

  test "an untagged timelapse in the ship blocks approval until a reviewer tags it, then art is capped at 30%" do
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Drawing the tiles", duration: 6 * 3600),
                                    lapse_row("tl-old", "Last month", duration: 3600, at: @window.begin - 1.day) ])
    sign_in_as @reviewer

    approve
    assert_response :unprocessable_entity
    assert_select "body", text: /1 timelapse in this ship isn't tagged/

    get review_project_lapses_path(@project)
    assert_select ".review-lapses__item", count: 2
    assert_select "turbo-frame#review_lapses", text: /Tag 1 timelapse from this ship/

    post review_project_lapse_classifications_path(@project), params: { lapse_id: "tl-art", kind: "art" }
    assert_redirected_to review_project_path(@project, pane: "lapses")
    follow_redirect!
    assert_select "#pane-panel-lapses:not([hidden])"
    get review_project_lapses_path(@project)
    save_artifact("review_lapses_tagged")
    assert_select "button[aria-pressed=true]", text: "Art"
    assert_select "turbo-frame#review_lapses", text: /Tagged by/

    approve(approved_hours: "10")
    assert_response :unprocessable_entity
    assert_select "body", text: /Art time can be at most 30% of the approved hours/

    approve
    assert_redirected_to review_project_path(@project)
    review = @project.hour_reviews.newest_first.first
    assert_equal 6 * 3600, review.art_seconds
    # 4h of other work allows 4 * 3/7 = 1.71h of art.
    assert_equal 4 * 3600 + HourReview.art_allowance(4 * 3600), review.approved_seconds
    assert_in_delta 0.3, review.kept_art_seconds.to_f / review.approved_seconds, 0.001
    deflation = Airtable::YswsRow.new(review).fields[Airtable::YswsRow::DEFLATION_FIELD]
    assert_includes deflation, "Art cap (30%): 6.00h of art time reduced to 1.71h so art is 30% of the 5.71h total"
    assert_includes deflation, "Art sources: Lapse https://lapse.hackclub.com/timelapse/tl-art tagged art (6.00h)"
  end

  test "the Airtable deflation cell lists art time by tool and timelapse tag" do
    record_ship_hours(@project, seconds: 10 * 3600, art_seconds: 3600, lapse_seconds: 4 * 3600,
                                art_languages: { "Aseprite" => 1200, "Figma" => 2400 })
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art, duration_seconds: 3 * 3600,
                                recorded_at: 1.day.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-hw", kind: :hardware, duration_seconds: 3600,
                                recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Painting", duration: 3 * 3600, at: 1.day.ago),
                                    lapse_row("tl-hw", "Wiring", duration: 3600, at: 1.day.ago) ])
    sign_in_as @reviewer

    approve
    assert_redirected_to review_project_path(@project)
    deflation = Airtable::YswsRow.new(@project.hour_reviews.newest_first.first).deflation
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/airtable_art_deflation.txt"), deflation)
    assert_includes deflation, "Art cap (30%): 4.00h of art time reduced to 2.57h so art is 30% of the 8.57h total"
    assert_includes deflation, "Art sources: Figma (Hackatime extension) 0.67h, Aseprite (Hackatime extension) 0.33h, " \
                               "Lapse https://lapse.hackclub.com/timelapse/tl-art tagged art (3.00h)\n"
  end

  test "art under the cap still lists its sources in the Airtable deflation cell" do
    record_ship_hours(@project, seconds: 10 * 3600, art_seconds: 3000, art_languages: { "Figma" => 3000 })
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    stub_lapse_project_timelapses([])
    sign_in_as @reviewer

    approve
    deflation = Airtable::YswsRow.new(@project.hour_reviews.newest_first.first).deflation
    assert_includes deflation, "Art cap (30%): 0.83h of art time, all counted"
    assert_includes deflation, "Art sources: Figma (Hackatime extension) 0.83h\n"
  end

  test "a Turbo request tags a timelapse without a redirect and updates the hours" do
    turbo = { "Accept" => "text/vnd.turbo-stream.html" }
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Drawing the tiles", duration: 6 * 3600),
                                    lapse_row("tl-hw", "Soldering", duration: 3600) ])
    sign_in_as @reviewer

    post review_project_lapse_classifications_path(@project), params: { lapse_id: "tl-hw", kind: "hardware", list: "flagged" },
                                                              headers: turbo
    assert_response :success
    assert_select "turbo-stream[action=replace][target=?] template", "lapse_tags_tl-hw" do
      assert_select "button[aria-pressed=true]", text: "Hardware"
      assert_select "input[name=list][value=flagged]"
    end
    assert_select("turbo-stream[action=update][target=?] template", "review-lapses-untagged") { assert_select "p", text: /Tag 1 timelapse/ }
    assert_select "turbo-stream[action=replace][target=?]", "review-summary"
    assert_select "turbo-stream[target=review-form]", count: 0

    post review_project_lapse_classifications_path(@project), params: { lapse_id: "tl-art", kind: "art" }, headers: turbo
    save_artifact("review_lapse_tag_turbo_stream")
    assert_response :success
    assert_select("turbo-stream[action=update][target=?] template", "review-lapses-untagged") { assert_select "p", count: 0 }
    assert_select("turbo-stream[action=replace][target=?] template", "review-summary") { assert_select "dd", text: /1\.71h counted, 30% cap/ }
    assert_select "turbo-stream[action=update][target=?] template", "review-form" do
      assert_select "[data-review-form-default-hours-value=?]", "5.71"
    end
  end

  test "hardware timelapses and art under the cap count in full" do
    stub_lapse_project_timelapses([ lapse_row("tl-hw", "Soldering", duration: 5 * 3600),
                                    lapse_row("tl-sketch", "Sketch", duration: 3600) ])
    sign_in_as @reviewer
    post review_project_lapse_classifications_path(@project), params: { lapse_id: "tl-hw", kind: "hardware" }
    post review_project_lapse_classifications_path(@project), params: { lapse_id: "tl-sketch", kind: "art" }

    approve
    assert_redirected_to review_project_path(@project)
    assert_equal 10.0, @project.hour_reviews.newest_first.first.approved_hours
  end

  test "an art timelapse of an Aseprite session isn't counted twice" do
    record_ship_hours(@project, seconds: 10 * 3600, art_seconds: 3 * 3600, lapse_seconds: 2 * 3600,
                                art_overlap_seconds: 2 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art, duration_seconds: 2 * 3600,
                                recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Drawing the tiles", duration: 2 * 3600, at: 1.day.ago) ])
    sign_in_as @reviewer

    approve
    assert_redirected_to review_project_path(@project)
    review = @project.hour_reviews.newest_first.first
    assert_equal 3 * 3600, review.art_seconds
    assert_equal 10.0, review.approved_hours
  end

  test "Aseprite time and a separate art timelapse add up" do
    record_ship_hours(@project, seconds: 10 * 3600, art_seconds: 3 * 3600, lapse_seconds: 3 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art, duration_seconds: 3 * 3600,
                                recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Painting", duration: 3 * 3600, at: 1.day.ago) ])
    sign_in_as @reviewer

    approve
    assert_redirected_to review_project_path(@project)
    review = @project.hour_reviews.newest_first.first
    assert_equal 6 * 3600, review.art_seconds
    assert_equal 5.71, review.approved_hours
  end

  test "typing the maximum shown approves it even when it rounds the same as the tracked hours" do
    record_ship_hours(@project, seconds: 36_000, art_seconds: 10_804)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    sign_in_as @reviewer

    approve(approved_hours: "10.0", hours_justification: "Matches the commits.")
    assert_redirected_to review_project_path(@project)
    review = @project.hour_reviews.newest_first.first
    assert_equal review.max_approvable_seconds, review.approved_seconds
    assert_operator review.approved_seconds, :<, 36_000
  end

  test "approving uses a timelapse's length from Lapse when it was tagged before Lapse finished processing it" do
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 6 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art, duration_seconds: 0,
                                recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Drawing", duration: 6 * 3600, at: 1.day.ago) ])
    sign_in_as @reviewer

    approve
    assert_redirected_to review_project_path(@project)
    review = @project.hour_reviews.newest_first.first
    assert_equal 6 * 3600, review.art_seconds
    assert_equal 5.71, review.approved_hours
  end

  test "the review page picks up a timelapse's length once Lapse has processed it, so the default hours approve" do
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 6 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art, duration_seconds: 0,
                                recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Drawing", duration: 6 * 3600, at: 1.day.ago) ])
    sign_in_as @reviewer

    get review_project_path(@project)
    assert_select "input[name='review_decision[approved_hours]'][value='5.71']"

    approve(approved_hours: "5.71")
    assert_redirected_to review_project_path(@project)
    assert_equal 5.71, @project.hour_reviews.newest_first.first.approved_hours
  end

  test "a fraud deduction lowers the hours even after a timelapse was retagged as art" do
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 6 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    tag = LapseClassification.create!(project: @project, lapse_id: "tl-hw", kind: :hardware,
                                      duration_seconds: 6 * 3600, recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-hw", "Wiring", duration: 6 * 3600, at: 1.day.ago) ])
    sign_in_as @reviewer
    approve
    review = @project.hour_reviews.newest_first.first
    assert_equal 10.0, review.approved_hours

    tag.update!(kind: :art)
    assert review.correct_hours!(seconds: 9 * 3600, by: create_user(role: :admin), reason: "Fraud review deduction approved.",
                                 member_reason: "Some of the time didn't hold up.")
    assert_equal 9.0, review.reload.approved_hours
    assert_equal 0, review.art_seconds
  end

  test "the review page warns about timelapse time no tagged timelapse accounts for, and an expired Lapse connection" do
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 4 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art, duration_seconds: 3600,
                                recorded_at: 1.day.ago)
    @maker.update!(lapse_token_expires_at: 1.day.ago)
    sign_in_as @reviewer

    get review_project_path(@project)
    save_artifact("review_lapse_warnings")
    assert_select "dd", text: /Hackatime counted 4.0h of timelapse time, but the tagged timelapses only add up to 1.0h/
    assert_select "dd", text: /Lapse account isn't connected, or the connection expired/
  end

  test "many short tagged timelapses don't raise the unaccounted warning for Hackatime's two minutes per gap" do
    durations = [ 357, 1510, 705, 610, 2214, 196, 640, 1852, 407 ]
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 9816)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    durations.each_with_index do |duration, i|
      LapseClassification.create!(project: @project, lapse_id: "tl-#{i}", kind: :art, duration_seconds: duration,
                                  recorded_at: 1.day.ago + i.minutes)
    end
    sign_in_as @reviewer

    get review_project_path(@project)
    save_artifact("review_lapse_warnings_many_short")
    assert_select "dd", text: /Hackatime counted/, count: 0

    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 9816 + 1800)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    get review_project_path(@project)
    assert_select "dd", text: /Hackatime counted 3.23h of timelapse time, but the tagged timelapses only add up to 2.36h/
  end

  test "a staff correction after retagging an art timelapse as hardware can raise the hours past the old cap" do
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 6 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    tag = LapseClassification.create!(project: @project, lapse_id: "tl-art", kind: :art,
                                      duration_seconds: 6 * 3600, recorded_at: 1.day.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-art", "Wiring", duration: 6 * 3600, at: 1.day.ago) ])
    sign_in_as @reviewer
    approve
    review = @project.hour_reviews.newest_first.first
    assert_equal 5.71, review.approved_hours

    tag.update!(kind: :hardware)
    assert review.correct_hours!(seconds: 10 * 3600, by: create_user(role: :admin), reason: "Hardware, not art.",
                                 member_reason: "Your timelapse was wiring, so all of it counts.")
    assert_equal 0, review.reload.art_seconds
    assert_equal 10 * 3600, review.computed_seconds
  end

  test "art timelapses count the time Hackatime counted for them, not their length on Lapse" do
    record_ship_hours(@project, seconds: 10 * 3600, lapse_seconds: 3 * 3600)
    @project.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    [ [ "tl-art", :art, 4 ], [ "tl-hw", :hardware, 2 ] ].each do |id, kind, hours|
      LapseClassification.create!(project: @project, lapse_id: id, kind: kind, duration_seconds: hours * 3600,
                                  recorded_at: 1.day.ago)
    end

    # Hackatime counted 3h for 6h of recordings, so the 4h art recording is 2h.
    assert_equal 2 * 3600, @project.current_ship_snapshot.window_art_seconds
  end

  test "a tag belongs to one project and doesn't count as tagged on another" do
    other = create_shipped_project(user: @maker, hackatime_names: %w[beta])
    record_ship_hours(other, seconds: 3600, lapse_seconds: 3600)
    other.current_ship_snapshot.update!(window_start_at: 3.days.ago)
    stub_lapse_project_timelapses([ lapse_row("tl-shared", "Shared", duration: 3600, at: 1.day.ago) ])
    sign_in_as @reviewer

    post review_project_lapse_classifications_path(@project), params: { lapse_id: "tl-shared", kind: "art" }
    post review_project_lapse_classifications_path(other), params: { lapse_id: "tl-shared", kind: "hardware" }

    assert_equal %w[art hardware], [ @project, other ].map { LapseClassification.find_by!(project: it, lapse_id: "tl-shared").kind }
    assert_equal 0, other.current_ship_snapshot.window_art_seconds

    LapseClassification.where(project: other).delete_all
    @project = other
    approve
    assert_response :unprocessable_entity
    assert_select "body", text: /1 timelapse in this ship isn't tagged/
  end

  test "a ship fetched before art time was tracked has to be fetched again" do
    @project.current_ship_snapshot.update!(art_overlap_seconds: nil)
    sign_in_as @reviewer

    approve
    assert_response :unprocessable_entity
    assert_select "body", text: /haven't been fetched/
  end

  test "opening the review page fetches a ship that was fetched before art time was tracked" do
    @project.current_ship_snapshot.update!(art_seconds: nil, lapse_seconds: nil, art_overlap_seconds: nil)
    @maker.update!(hackatime_access_token: "tok", hackatime_token_expires_at: 1.hour.from_now)
    stub_request(:get, %r{/api/v1/users/4821/stats}).with(query: hash_including("features" => "languages"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: { languages: [ { name: "Aseprite", total_seconds: 3600 } ] } }.to_json)
    stats = stub_request(:get, %r{/api/v1/users/4821/stats}).with(query: hash_including("total_seconds" => "true"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { total_seconds: 8 * 3600 }.to_json)
    sign_in_as @reviewer

    get review_project_path(@project)
    assert_response :success
    save_artifact("review_art_refetch")
    assert_select "dt", text: "Art time"
    assert_equal 3600, @project.current_ship_snapshot.reload.art_seconds
    assert @project.current_ship_snapshot.art_figures_fetched?

    WebMock.reset_executed_requests!
    get review_project_path(@project)
    assert_not_requested stats
  end

  test "a failed fetch for a ship from before art time was tracked isn't retried on every page view" do
    @project.current_ship_snapshot.update!(art_seconds: nil, lapse_seconds: nil, art_overlap_seconds: nil)
    @maker.update!(hackatime_access_token: "tok", hackatime_token_expires_at: 1.hour.from_now)
    stats = stub_request(:get, %r{/api/v1/users/4821/stats}).to_return(status: 502, body: "down")
    sign_in_as @reviewer

    get review_project_path(@project)
    assert_response :success
    assert_requested stats, at_least_times: 1

    WebMock.reset_executed_requests!
    get review_project_path(@project)
    assert_response :success
    assert_not_requested stats
  end

  test "Lapse being down blocks approval rather than skipping the check" do
    stub_request(:get, %r{/api/hackatime/timelapsesForProject}).to_return(status: 502, body: "down")
    sign_in_as @reviewer

    approve
    assert_response :unprocessable_entity
    assert_select "body", text: /Couldn't reach Lapse/
  end

  test "Aseprite, Blender and Figma time from Hackatime counts as art" do
    @maker.update!(hackatime_access_token: "tok", hackatime_token_expires_at: 1.hour.from_now)
    stub_request(:get, %r{/api/v1/users/4821/stats}).with(query: hash_including("features" => "languages"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: { languages: [ { name: "Aseprite", total_seconds: 2 * 3600 },
                                              { name: "Blender", total_seconds: 3600 },
                                              { name: "Figma", total_seconds: 3600 },
                                              { name: "Ruby", total_seconds: 4 * 3600 } ] } }.to_json)
    stub_request(:get, %r{/api/v1/users/4821/stats}).with(query: hash_including("total_seconds" => "true"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { total_seconds: 8 * 3600 }.to_json)
    sign_in_as @reviewer

    post fetch_hours_review_project_path(@project)
    assert_equal 4 * 3600, @project.current_ship_snapshot.reload.art_seconds

    get review_project_path(@project)
    save_artifact("review_art_summary")
    assert_select "dt", text: "Art time"
  end

  test "a member tags each timelapse they attach, and can't change a reviewer's tag" do
    stub_request(:get, MINE_URL).with(query: hash_including({}))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { ok: true, data: { timelapses: [ lapse_row("tl-a", "Tiles", duration: 3600),
                                                         lapse_row("tl-b", "Case", duration: 1800) ],
                                           nextCursor: nil } }.to_json)
    LapseClassification.create!(project: @project, lapse_id: "tl-b", kind: :hardware, classified_by: @reviewer,
                                duration_seconds: 1800, recorded_at: @window.begin + 1.hour)
    @project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_as @maker

    get project_lapse_timelapses_path(@project, selected: %w[tl-a tl-b])
    save_artifact("lapse_picker_kinds")
    assert_select "input[type=radio][name='devlog[lapse_kinds][tl-a]']", count: 3
    assert_select "[data-lapse-id='tl-b']", text: /Hardware, set by a reviewer/

    body = "Drew the tile set and printed the case for the handheld."
    post project_devlogs_path(@project), params: { devlog: { body: body, lapse_ids: %w[tl-a tl-b] } }
    assert_select "body", text: /Choose art, hardware or other for each timelapse/
    assert_nil LapseClassification.find_by(lapse_id: "tl-a")

    post project_devlogs_path(@project), params: {
      devlog: { body: body, lapse_ids: %w[tl-a tl-b], lapse_kinds: { "tl-a" => "art", "tl-b" => "art" } }
    }
    assert_redirected_to project_path(@project)
    assert_equal "art", LapseClassification.find_by!(lapse_id: "tl-a").kind
    assert_equal "hardware", LapseClassification.find_by!(lapse_id: "tl-b").kind

    devlog = @project.devlogs.newest_first.first
    LapseClassification.where(lapse_id: "tl-a").delete_all
    @project.update_columns(status: Project.statuses[:rejected])
    patch project_devlog_path(@project, devlog),
          params: { devlog: { body: "#{body} Edited.", lapse_ids: %w[tl-a tl-b] } }
    assert_redirected_to project_path(@project, anchor: "devlog_#{devlog.id}")
  end
end
