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

  test "the map announces unread announcements once, newest first" do
    sign_in_as(@maker)
    assert_no_selector "dialog#announcements[open]"

    Announcement.create!(title: "Round one wrapped", body: "Thanks for shipping.", published: true,
                         published_at: 2.days.ago)
    Announcement.create!(title: "Round two is open", published: true, created_by: create_user(admin: true, name: "Quirrel"),
                         body: "## Bring something finished\n\nThe shop restocks on Friday.")

    visit overview_path
    within "dialog#announcements" do
      assert_selector "h1", text: "Round two is open"
      assert_text "Bring something finished"
      assert_text "1/2"
      click_on "Older"
      assert_selector "h1", text: "Round one wrapped"
    end
    screenshot "10-home-announcements"

    visit overview_path
    assert_no_selector "dialog#announcements[open]"
    assert_not_nil @maker.reload.announcements_read_at
    assert_no_selector "[data-menu-target=dot]", visible: true

    find(".band__button[data-panel='settings']").click
    click_on "Announcements"
    assert_selector "dialog#announcements[open] h1", text: "Round two is open"
    screenshot "11-home-announcements-again"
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
    record_ship_hours(@project, seconds: 11.5.hours.to_i)
    @project.comment!(actor: second, internal: true, body: "Demo works now. Firefox and Chrome both fine.")
    @project.comment!(actor: reviewer, internal: false, body: "Thanks for the quick turnaround.")

    sign_in_as(reviewer)

    visit review_root_path
    assert_selector "h1", text: "Review"
    assert_text "Wayward Compass"
    screenshot "12-review-queue"

    click_through "Wayward Compass", to: "Wayward Compass"
    assert_text "shipped this again"
    assert_no_text "rejected this"
    find("summary", text: /show the earlier ships/i).click
    assert_text "shipped this"
    assert_text "rejected this"
    assert_text "Commit history looks thin"
    screenshot "13-review-submission"

    select "Approval", from: "review_kind"
    fill_in "review_decision[message]", with: "Approved. The incremental redraw is clever work."
    fill_in "review_decision[technical_features]", with: "Incremental canvas redraw, undo history."
    click_on "Approve"
    assert_selector "textarea[name='review_decision[justification]']:invalid"
    assert_no_text "approved this"
    screenshot "14-review-refused"

    fill_in "review_decision[justification]", with: "78 commits over three weeks, pace consistent " \
                                                    "with 11.5h. Demo and README check out. Nothing discounted."
    click_on "Approve"
    within("[data-review-form-target=preview]") { click_on "Send" }
    assert_text "Approved."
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

  private

  def click_through(label, to:, tries: 3, wait: 3)
    tries.times do
      click_on label, match: :first
      return if has_selector?("h1", text: to, wait: wait)
    end

    assert_selector "h1", text: to
  end
end
