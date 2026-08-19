# frozen_string_literal: true

require "application_system_test_case"

# The markdown bar, in a browser: the buttons are only worth anything if they
# actually write into the box.
class DevlogWritingTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    @project = create_project(user: @maker, hackatime_names: %w[thing])
    @project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_as(@maker)
  end

  def box = find("#devlog_body")

  test "the bar writes markdown around what is selected" do
    visit project_path(@project)

    box.fill_in with: "shipped the ledger"
    # Select the last word, which is what a person would have highlighted.
    page.execute_script("const f = document.getElementById('devlog_body'); " \
                        "f.setSelectionRange(f.value.length - 6, f.value.length)")
    click_on "Bold"

    assert_equal "shipped the **ledger**", box.value
  end

  test "the bar marks whole lines for a heading, a quote and a list" do
    visit project_path(@project)

    box.fill_in with: "What I built"
    click_on "Heading"

    assert_equal "## What I built", box.value

    click_on "Heading"

    assert_equal "What I built", box.value, "pressing it again takes it back off"
  end

  # The caret is left after the marked line rather than over it. Selecting the
  # line meant the next keystroke replaced the heading somebody had just asked
  # for.
  test "typing after a heading keeps the heading" do
    visit project_path(@project)

    box.fill_in with: "What I built"
    click_on "Heading"
    box.send_keys(" today")

    assert_equal "## What I built today", box.value
  end

  test "a link goes in with the address left to fill" do
    visit project_path(@project)

    box.fill_in with: "the demo"
    page.execute_script("document.getElementById('devlog_body').select()")
    click_on "Link"

    assert_equal "[the demo](https://)", box.value
  end
end
