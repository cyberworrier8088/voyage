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

  test "the devlog form caps the body and link at the lengths the model accepts" do
    log_seconds(8.hours.to_i)
    get project_path(@project)

    assert_select "textarea[name='devlog[body]'][maxlength=?]", Devlog::BODY_MAX.to_s
    assert_select "input[name='devlog[link]'][maxlength='2000']"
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
