# frozen_string_literal: true

require "test_helper"

class DevlogWritingTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @project = create_project(user: @user, hackatime_names: %w[thing])
    sign_in_as(@user)
  end

  def log_seconds(total)
    @project.hackatime_links.first.update!(counted_seconds: total)
  end

  def body = "Wired the ledger up to the coins page and fixed an off-by-one in the streak count."

  # Browsers count a line break as one character for maxlength but submit it as CRLF.
  test "a body at the limit with line breaks is not rejected for the CRLF the browser sends" do
    log_seconds(8.hours.to_i)
    text = Array.new(10) { "a" * ((Devlog::BODY_MAX - 10) / 10) }.join("\r\n")
    assert_equal Devlog::BODY_MAX - 1, text.gsub("\r\n", "\n").length

    assert_difference "Devlog.count", 1 do
      post project_devlogs_path(@project), params: { devlog: { body: text } }
    end
    assert_not_includes @project.devlogs.last.body, "\r"
  end

  test "a devlog goes in once the hours are there" do
    log_seconds(8.hours.to_i)
    get project_path(@project)

    assert_select ".devlog-post"

    assert_difference "Devlog.count", 1 do
      post project_devlogs_path(@project), params: { devlog: { body: body } }
    end

    assert_redirected_to project_path(@project)
    follow_redirect!

    assert_select "#devlogs", text: /off-by-one/, count: 0
    assert_select ".timeline-entry", text: /off-by-one/
    assert_select ".devlog-verdict", text: /Unreviewed/
    assert @project.events.reload.last.devlogged?
  end

  test "a devlog counts the time Hackatime has now, not the stale cached total" do
    user = connected_user
    project = create_project(user: user, hackatime_names: %w[thing])
    project.hackatime_links.first.update!(counted_seconds: 1.hour.to_i, counted_at: 3.hours.ago)
    stub_hackatime_projects([ { name: "thing", total_seconds: 2.hours.to_i } ])
    sign_in_as(user)

    post project_devlogs_path(project), params: { devlog: { body: body } }

    assert_redirected_to project_path(project)
    assert_equal 2.hours.to_i, project.devlogs.last.covered_seconds
    assert_equal 0, Devlog.seconds_since_last(project.reload)

    follow_redirect!
    File.write(Rails.root.join("tmp/screenshots/devlog_fresh_hours.html"), response.body)
  end

  test "a devlog still posts on the cached total when Hackatime is down" do
    user = connected_user
    project = create_project(user: user, hackatime_names: %w[thing])
    project.hackatime_links.first.update!(counted_seconds: 1.hour.to_i, counted_at: 3.hours.ago)
    stub_request(:get, hackatime_url("/api/v1/authenticated/projects"))
      .with(query: hash_including({})).to_return(status: 503)
    sign_in_as(user)

    assert_difference "Devlog.count", 1 do
      post project_devlogs_path(project), params: { devlog: { body: body } }
    end
    assert_equal 1.hour.to_i, project.devlogs.last.covered_seconds
  end

  test "a saved draft fills the form and is deleted once the devlog is posted" do
    log_seconds(8.hours.to_i)
    patch project_devlog_draft_path(@project), params: { devlog: { body: body, link: "https://example.com/r" } }
    assert_response :no_content

    get project_path(@project)
    assert_select "textarea[name='devlog[body]']", text: /off-by-one/
    assert_select "input[name='devlog[link]'][value='https://example.com/r']"

    post project_devlogs_path(@project), params: { devlog: { body: body } }
    assert_redirected_to project_path(@project)
    assert_nil @project.reload_devlog_draft
  end

  test "emptying every field deletes the draft" do
    patch project_devlog_draft_path(@project), params: { devlog: { body: "half a thought" } }
    patch project_devlog_draft_path(@project), params: { devlog: { body: "", link: "" } }

    assert_response :no_content
    assert_nil @project.reload_devlog_draft
  end

  test "nobody can save a draft on somebody else's project" do
    theirs = create_project(hackatime_names: %w[other])
    patch project_devlog_draft_path(theirs), params: { devlog: { body: body } }

    assert_response :not_found
    assert_nil theirs.reload_devlog_draft
  end

  test "the devlog form caps the body and link at the lengths the model accepts" do
    log_seconds(8.hours.to_i)
    get project_path(@project)

    assert_select "textarea[name='devlog[body]'][maxlength=?]", Devlog::BODY_MAX.to_s
    assert_select "input[name='devlog[link]'][maxlength='2000']"
  end

  test "a devlog takes up to five images or videos and shows them all" do
    get project_path(@project)
    assert_select "input[type=file][name='devlog[media][]'][multiple]"

    six = Array.new(6) { |i| screenshot_upload(as: "shot-#{i}.png") }
    assert_no_difference "Devlog.count" do
      post project_devlogs_path(@project), params: { devlog: { body: body, media: six } }
    end
    assert_response :unprocessable_content
    assert_select ".field-error, [id$='media_error']", text: /at most 5 files/

    post project_devlogs_path(@project), params: { devlog: { body: body, media: six.first(2) } }
    assert_redirected_to project_path(@project)
    assert_equal 2, Devlog.last.media.count

    get project_path(@project)
    assert_select ".devlog-media--grid img", count: 2
    File.write(Rails.root.join("tmp/screenshots/devlog_two_media.html"), response.body)
  end

  test "nobody can devlog on somebody else's submission" do
    theirs = create_project(hackatime_names: %w[other])
    theirs.hackatime_links.first.update!(counted_seconds: 20.hours.to_i)

    assert_no_difference "Devlog.count" do
      post project_devlogs_path(theirs), params: { devlog: { body: body } }
    end

    assert_response :not_found
  end

  test "the second walkthrough explains devlogs and is only shown once" do
    @user.update!(devlog_tour_seen_at: nil)
    get project_path(@project)

    assert_select ".tour"

    post tour_path(key: :devlog)

    assert_response :no_content
    assert @user.reload.devlog_tour_seen_at.present?

    get project_path(@project)

    assert_select ".tour", false
  end

  test "html in a devlog arrives as words" do
    log_seconds(8.hours.to_i)
    post project_devlogs_path(@project),
         params: { devlog: { body: "<script>alert(1)</script> and a whole lot more text besides." } }

    get project_path(@project)

    assert_no_match(/<script>/, response.body)
    assert_select ".devlog-body", text: /alert\(1\)/
  end
end
