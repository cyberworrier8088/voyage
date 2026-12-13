# frozen_string_literal: true

require "application_system_test_case"

class ReviewPageLayoutTest < ApplicationSystemTestCase
  setup do
    @reviewer = create_reviewer(name: "Myla")
  end

  %w[light dark].each do |theme|
    test "a reshipped hardware project keeps approve and the reship note on screen in the #{theme} theme" do
      project = create_shipped_project(project_type: :hardware, platforms: [], hackatime_names: %w[board])
      project.reject!(reviewer: create_reviewer, reason: "Add the PCB files.")
      assert project.reload.ship!(actor: project.user, summary: "Added the PCB files and a battery holder.")
      record_ship_hours(project.reload, seconds: 11_160)
      sign_in_as @reviewer
      visit root_path
      execute_script("document.cookie = 'theme=#{theme}; path=/'")

      open_review(project, review_kind: "approve")
      assert_selector "html[data-theme=#{theme}]"
      assert_text "Hardware checklist"
      assert_approve_in_view
      screenshot "review-page/edge-hardware-reship-#{theme}"

      note = find(".review-decision dd", text: "Added the PCB files and a battery holder.")
      execute_script("arguments[0].scrollIntoView({ block: 'center' })", note)
      assert_approve_in_view
      screenshot "review-page/edge-hardware-reship-#{theme}-note"
    end
  end

  test "an admin sees a flagged project and can still approve it" do
    project = shipped_with_hours
    project.flag!(actor: @reviewer, body: "The demo video is someone else's.")
    sign_in_as create_user(admin: true)

    open_review(project, review_kind: "approve")
    assert_text "Flagged for an admin"
    assert_approve_in_view
    screenshot "review-page/edge-flagged-admin"
  end

  test "a claim held by another reviewer leaves only the comment form" do
    project = shipped_with_hours
    assert project.claim!(create_reviewer(name: "Iselda"))
    sign_in_as @reviewer

    open_review(project)
    assert_text "Iselda is reviewing this for 30 more minutes."
    assert_no_selector "select[name=review_kind] option[value=approve]"
    assert_in_view find(".review-decision").find_button("Add comment")
    screenshot "review-page/edge-claimed-by-other"
  end

  test "AI time above zero shows the AI checkbox without pushing approve off screen" do
    project = shipped_with_hours(ai_seconds: 3 * 3600)
    sign_in_as @reviewer

    open_review(project, review_kind: "approve")
    assert_text "3.0h AI-assisted"
    assert_field "AI time at a third", visible: :all
    assert_approve_in_view
    screenshot "review-page/edge-ai-hours"
  end

  test "two failed checks fit in the facts column" do
    project = shipped_with_hours
    record_check_run(project, results: [
      ProjectChecks::Result.failure(:demo_reachable, :hard, "The demo link answered 404 Not Found."),
      ProjectChecks::Result.failure(:readme_present, :hard, "The repository has no README.")
    ]).update!(ship_snapshot: project.current_ship_snapshot)
    sign_in_as @reviewer

    open_review(project, review_kind: "approve")
    assert_text "2 checks failed"
    assert_approve_in_view
    screenshot "review-page/edge-checks-failed"
  end

  test "a failed fraud report shows its trust score" do
    project = shipped_with_hours
    project.update_columns(fraud_project_id: "joe-1")
    project.store_integrity!(passed: false, trust_score: 3, reason: "Heartbeats from two machines at once.")
    sign_in_as @reviewer

    open_review(project, review_kind: "approve")
    assert_text "Failed (3/10)"
    fraud = find("dt", text: "Fraud").find(:xpath, "following-sibling::dd[1]")
    chip, key = fraud.find("button.chip"), fraud.find("a[aria-label='Open fraud review']")
    assert_in_delta chip.rect.y, key.rect.y, 8, "the fraud key wrapped below its pill"
    assert_approve_in_view
    screenshot "review-page/edge-fraud-failed"
  end

  test "a 2000-character blurb stays inside the card when opened" do
    blurb = ("A modular synth that patches itself over MIDI. " * 50).first(2000)
    project = shipped_with_hours(description: blurb)
    sign_in_as @reviewer

    open_review(project, review_kind: "approve")
    assert_approve_in_view
    screenshot "review-page/edge-long-blurb"

    find(".review-blurb__summary").click
    assert_selector ".review-blurb[open]"
    assert_no_horizontal_overflow
    assert_approve_in_view
    screenshot "review-page/edge-long-blurb-open"
  end

  private

  def shipped_with_hours(ai_seconds: 0, **attrs)
    project = create_shipped_project(hackatime_names: %w[alpha], **attrs)
    record_ship_hours(project, seconds: 12 * 3600, ai_seconds: ai_seconds)
  end

  def open_review(project, **params)
    page.current_window.resize_to(1440, 740)
    visit review_project_path(project, **params)
    assert_selector ".review-summary"
    assert_no_horizontal_overflow
  end

  def assert_no_horizontal_overflow
    overflow = evaluate_script(<<~JS)
      ["html", ".review-decision"].map((s) => {
        const el = document.querySelector(s)
        return el.scrollWidth - el.clientWidth
      })
    JS
    assert_equal [ 0, 0 ], overflow
  end

  def assert_approve_in_view
    assert_in_view find(".review-decision").find_button("Approve")
  end

  def assert_in_view(element)
    bottom = evaluate_script("arguments[0].getBoundingClientRect().bottom", element)
    assert_operator bottom, :<=, evaluate_script("window.innerHeight")
  end
end
