# frozen_string_literal: true

require "test_helper"

class Ui::PanelComponentTest < ViewComponent::TestCase
  test "tones are modifiers and unknown ones fall back to the default plate" do
    render_inline(Ui::PanelComponent.new(tone: :warning)) { "x" }
    assert_selector "section.plate.plate--warning"

    render_inline(Ui::PanelComponent.new(tone: :mystery, accent: :mystery)) { "x" }
    assert_selector "section.plate"
    assert_no_selector ".plate--mystery"
    assert_no_selector ".plate--accent-mystery"
  end
end
