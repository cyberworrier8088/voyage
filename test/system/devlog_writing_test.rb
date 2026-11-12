# frozen_string_literal: true

require "application_system_test_case"

class DevlogWritingSystemTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    @project = create_project(user: @maker, hackatime_names: %w[thing])
    @project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_as(@maker)
  end

  def box = find("#devlog_body")

  test "a devlog posted by mistake is deleted from its edit page" do
    devlog = create_devlog(@project)
    visit edit_project_devlog_path(@project, devlog)
    screenshot "devlog_edit_with_delete"

    accept_confirm { click_on "Delete devlog" }
    assert_text "Devlog deleted."
    assert_not Devlog.exists?(devlog.id)
  end

  test "the bar writes markdown around what is selected" do
    visit project_path(@project)

    box.fill_in with: "shipped the ledger"
    page.execute_script("const f = document.getElementById('devlog_body'); " \
                        "f.setSelectionRange(f.value.length - 6, f.value.length)")
    click_on "Bold"

    assert_equal "shipped the **ledger**", box.value
  end

  test "typing after a heading keeps the heading" do
    visit project_path(@project)

    box.fill_in with: "What I built"
    click_on "Heading"
    box.send_keys(" today")

    assert_equal "## What I built today", box.value
  end
end
