# frozen_string_literal: true

require "test_helper"

class Ui::ExternalLinkComponentTest < ViewComponent::TestCase
  test "renders an anchor for an http(s) url" do
    render_inline(Ui::ExternalLinkComponent.new("https://example.com/x"))

    assert_selector "a[href='https://example.com/x'][rel='noopener noreferrer'][target='_blank']"
  end

  test "refuses a javascript scheme" do
    render_inline(Ui::ExternalLinkComponent.new("javascript:alert(1)"))

    assert_no_selector "a"
    assert_text "—"
  end

  test "refuses data and other schemes" do
    [ "data:text/html,<script>", "ftp://example.com", "//example.com", "not a url at all" ].each do |url|
      render_inline(Ui::ExternalLinkComponent.new(url))

      assert_no_selector "a", visible: :all
    end
  end

  test "renders the placeholder when blank" do
    render_inline(Ui::ExternalLinkComponent.new(nil))

    assert_no_selector "a"
    assert_text "—"
  end
end
