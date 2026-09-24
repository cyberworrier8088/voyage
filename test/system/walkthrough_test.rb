# frozen_string_literal: true

require "application_system_test_case"

class WalkthroughTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))

    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER", verification_status: "verified",
                         ysws_eligible: true)
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")

    @project = create_project(user: @maker, title: "Wayward Compass",
                              description: "A pocket cartographer that redraws the map as you walk it. " \
                                            "Written over three weeks of very late nights.",
                              hackatime_names: %w[wayward-compass])
    @project.hackatime_links.first.update!(counted_seconds: 41_400, counted_at: Time.current)

    create_project(user: @maker, title: "Lumafly Lantern",
                   description: "A tiny lamp that follows your cursor.",
                   hackatime_names: %w[lantern])
  end

  test "walks the participant and admin surfaces" do
    visit root_path
    assert_selector "h1 img.landing-mark"
    screenshot "01-home"

    scroll_to find("section#marchlands"), align: :top
    assert_selector "section#marchlands article.letter", text: "Cecil"
    sleep 0.3
    screenshot "01b-home-marchlands"

    page.scroll_to(0, (page.evaluate_script("window.innerHeight") * 0.82).to_i)
    sleep 0.3
    screenshot "01c-home-seam"

    sign_in_as(@maker)

    assert_selector "h1", text: "The Marchlands"
    assert_selector ".menu-bar button[data-panel='settings']"
    assert_selector ".toast", text: "Welcome"
    screenshot "02-overview"

    find(".toast button[aria-label='Dismiss notification']").click
    assert_no_selector ".toast"

    click_through "Projects", to: "Projects"
    screenshot "02b-submissions"

    click_through "New project", to: "New project"
    screenshot "03-new-submission"

    visit project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "04-submission"

    sign_in_as(@admin)
    visit admin_root_path
    assert_selector "h1", text: "Overview"
    screenshot "05-admin-overview"

    click_through "Users", to: "Users"
    screenshot "06-admin-users"

    visit edit_admin_user_path(@maker)
    assert_selector "h1", text: "Cornifer"
    screenshot "07-admin-user-edit"

    visit admin_project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "08-admin-submission"
  end

  test "the landing page announces unread patch notes, then keeps quiet" do
    Setting.current.update!(patch_notes: "Round two is open. Bring something finished.")

    visit root_path
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"
    screenshot "10-home-patch-notes"

    visit root_path
    assert_no_selector "[role=dialog]", visible: true
    assert_no_selector "[data-menu-target=dot]", visible: true

    find(".menu-bar button[data-panel='notes']").click
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"

    find(".menu-bar button[data-panel='settings']").click
    assert_no_selector "[role=dialog][aria-label='Patch notes']", visible: true
    assert_selector "[role=dialog][aria-label='Settings']"
    screenshot "11-home-settings"
  end

  test "walks the review panel, from the queue to a decided trail" do
    reviewer = create_user(role: :reviewer, name: "Elderbug", email: "elderbug@example.com")
    second = create_user(role: :reviewer, name: "Iselda", email: "iselda@example.com")

    @project.ship!(actor: @maker)
    @project.comment!(actor: reviewer, internal: true,
                      body: "Commit history looks thin for 11 hours. Asking before I decide.")
    @project.reject!(reviewer: reviewer,
                     reason: "The demo link 404s and the README does not say how to run it.")

    Current.actor = @admin
    @project.update!(demo_url: "https://wayward-compass.example.com/play")
    Current.actor = nil

    @project.ship!(actor: @maker)
    @project.comment!(actor: second, internal: true, body: "Demo works now. Firefox and Chrome both fine.")
    @project.comment!(actor: reviewer, internal: false, body: "Thanks for the quick turnaround.")

    sign_in_as(reviewer)

    visit review_root_path
    assert_selector "h1", text: "The queue"
    assert_text "Wayward Compass"
    screenshot "12-review-queue"

    click_through "Wayward Compass", to: "Wayward Compass"
    assert_text "shipped this again"
    assert_no_text "rejected this"
    find("summary", text: /show the earlier ships/i).click
    assert_text "shipped this"
    assert_text "rejected this"
    assert_text "Commit history looks thin"
    assert_no_text "wayward-compass.example.com/play"
    check "Edits"
    assert_text "wayward-compass.example.com/play"
    screenshot "13-review-submission"

    select "Approval", from: "review_kind"
    fill_in "review_decision[message]", with: "Approved. The incremental redraw is clever work."
    click_on "Approve"
    assert_text "internal case for approving"
    assert_field "review_decision[message]", with: "Approved. The incremental redraw is clever work."
    screenshot "14-review-refused"

    fill_in "review_decision[justification]", with: "78 commits over three weeks, pace consistent " \
                                                    "with 11.5h. Demo and README check out. Nothing discounted."
    click_on "Approve"
    assert_text "Approved. The participant can read your note."
    assert_text "approved this"
    screenshot "15-review-approved"

    sign_in_as(@maker)
    visit project_path(@project)
    assert_text "Approved"
    assert_text "Thanks for the quick turnaround."
    assert_no_text "Commit history looks thin"
    assert_no_text "78 commits over three weeks"
    screenshot "16-submission-history"
  end

  test "shows the locked state to participants" do
    Setting.lock!("The gates are locked until the next round.")

    sign_in_as(@maker)
    visit projects_path

    assert_text "The gates are locked"
    screenshot "09-locked"
  end

  private

  def click_through(label, to:, tries: 3, wait: 3)
    tries.times do
      click_on label, match: :first
      return if has_selector?("h1", text: to, wait: wait)
    end

    assert_selector "h1", text: to
  end
end
