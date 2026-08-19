# frozen_string_literal: true

require "test_helper"

# The participant's half of devlogs: the panel on their own submission, the gate
# that decides whether the box is there, and what happens to what they type.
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

  test "the panel says what a devlog is worth and why the box is not there yet" do
    log_seconds(1.hour.to_i)
    get project_path(@project)

    assert_response :success
    assert_select ".project-devlogs"
    assert_select ".devlog-gate", text: /first devlog opens once this submission has 3 hours/
    assert_select ".devlog-post", false, "no box until the submission has the hours"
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

    # In the history rather than back in the panel: the panel is where a devlog
    # is written, the history is where it is read.
    assert_select ".project-devlogs", text: /off-by-one/, count: 0
    assert_select ".timeline-entry", text: /off-by-one/
    assert_select ".devlog-verdict", text: /Waiting on a reviewer/
    # Written when it was posted rather than when it is judged.
    assert @project.events.reload.last.devlogged?
  end

  test "a devlog too short to say anything comes back with the text still in the box" do
    log_seconds(8.hours.to_i)

    assert_no_difference "Devlog.count" do
      post project_devlogs_path(@project), params: { devlog: { body: "did stuff" } }
    end

    assert_response :unprocessable_content
    assert_select "textarea", text: /did stuff/
  end

  test "the gate refuses a second devlog inside the interval" do
    log_seconds(8.hours.to_i)
    post project_devlogs_path(@project), params: { devlog: { body: body } }

    get project_path(@project)

    assert_select ".devlog-gate", text: /opens after another 8 hours/
    assert_select ".devlog-post", false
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

  # The walk pays for finishing onboarding, and only the first one does.
  test "the devlog walkthrough pays nothing" do
    @user.update!(devlog_tour_seen_at: nil)

    assert_no_difference "LedgerEntry.count" do
      post tour_path(key: :devlog)
    end
  end


  # --- Markdown, a file and a link -----------------------------------------

  test "the body is written in markdown and rendered as markdown" do
    log_seconds(8.hours.to_i)
    get project_path(@project)

    # The bar over the box, which writes the markdown rather than styling it.
    assert_select ".markdown-bar__key[aria-label=?]", "Bold"

    post project_devlogs_path(@project),
         params: { devlog: { body: "**Shipped** the ledger, and the streak count is fixed now." } }

    get project_path(@project)

    assert_select ".devlog-body strong", text: "Shipped"
  end

  # Filtered as it is parsed rather than sanitised afterwards: a reviewer reads
  # these, and one of them being markup is one of them being an attack.
  test "html in a devlog arrives as words" do
    log_seconds(8.hours.to_i)
    post project_devlogs_path(@project),
         params: { devlog: { body: "<script>alert(1)</script> and a whole lot more text besides." } }

    get project_path(@project)

    assert_no_match(/<script>/, response.body)
    assert_select ".devlog-body", text: /alert\(1\)/
  end

  test "a video and a link come with it" do
    log_seconds(8.hours.to_i)

    assert_difference "Devlog.count", 1 do
      post project_devlogs_path(@project),
           params: { devlog: { body: body, link: "https://a-thing.example/demo",
                               media: fixture_file_upload("clip.mp4", "video/mp4") } }
    end

    devlog = Devlog.last

    assert devlog.media_video?
    get project_path(@project)

    assert_select ".devlog-media video"
    assert_select "a[href=?]", "https://a-thing.example/demo"
  end

  test "a file of the wrong sort keeps the writing on the page" do
    log_seconds(8.hours.to_i)

    assert_no_difference "Devlog.count" do
      post project_devlogs_path(@project),
           params: { devlog: { body: body,
                               media: fixture_file_upload("not_an_image.txt", "text/plain") } }
    end

    assert_response :unprocessable_content
    assert_select "textarea", text: /#{Regexp.escape(body)}/
  end
end
