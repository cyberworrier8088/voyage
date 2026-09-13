# frozen_string_literal: true

require "test_helper"

class Ui::BadgeComponentTest < ViewComponent::TestCase
  test "renders a chip with the tone as a modifier" do
    render_inline(Ui::BadgeComponent.new("Approved", tone: :green))

    assert_selector "span.chip.chip--green", text: "Approved"
  end

  test "the neutral tone has no modifier and an unknown tone is neutral" do
    render_inline(Ui::BadgeComponent.new("Draft"))
    assert_selector "span.chip", text: "Draft"
    assert_no_selector "[class*='chip--']"

    render_inline(Ui::BadgeComponent.new("Odd", tone: :brass))
    assert_no_selector ".chip--brass"
  end

  test "an icon is decorative and block content works as the label" do
    render_inline(Ui::BadgeComponent.new(tone: :gold, icon: "◈")) { "+12 coins" }

    assert_selector "span.chip.chip--gold span[aria-hidden=true]", text: "◈"
    assert_selector "span.chip", text: "+12 coins"
  end

  test "extra attributes merge onto the chip" do
    render_inline(Ui::BadgeComponent.new("3", tone: :grape, class: "chip--round", title: "Three"))

    assert_selector "span.chip.chip--grape.chip--round[title=Three]", text: "3"
  end
end
