# frozen_string_literal: true

require "test_helper"

class Ui::PanelComponentTest < ViewComponent::TestCase
  test "a bare panel is a plate with a padded body and no header" do
    render_inline(Ui::PanelComponent.new) { "body" }

    assert_selector "section.plate > .plate__body", text: "body"
    assert_no_selector ".plate__head"
    assert_no_selector ".plate__strip"
  end

  test "a title draws the accent band, and the accent is a modifier" do
    render_inline(Ui::PanelComponent.new(title: "Quests", subtitle: "Two today", accent: :gold)) { "x" }

    assert_selector "section.plate.plate--accent-gold .plate__head h2.plate__title", text: "Quests"
    assert_selector ".plate__head .plate__subtitle", text: "Two today"
  end

  test "tones are modifiers and unknown ones fall back to the default plate" do
    render_inline(Ui::PanelComponent.new(tone: :warning)) { "x" }
    assert_selector "section.plate.plate--warning"

    render_inline(Ui::PanelComponent.new(tone: :mystery, accent: :mystery)) { "x" }
    assert_selector "section.plate"
    assert_no_selector ".plate--mystery"
    assert_no_selector ".plate--accent-mystery"
  end

  test "actions sit in the header and the footer is a strip" do
    render_inline(Ui::PanelComponent.new(title: "Orders")) do |panel|
      panel.with_action { "act" }
      panel.with_footer { "foot" }
      "body"
    end

    assert_selector ".plate__head", text: "act"
    assert_selector ".plate__strip", text: "foot"
  end

  test "unpadded and scrolling bodies are flags on the body" do
    render_inline(Ui::PanelComponent.new(padded: false, scrolls: true, class: "review-evidence")) { "x" }

    assert_selector "section.plate.review-evidence > .plate__body.plate-scroll.\\!p-0"
  end
end
