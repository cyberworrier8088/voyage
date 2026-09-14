# frozen_string_literal: true

require "test_helper"

class Ui::ViewSwitchComponentTest < ViewComponent::TestCase
  test "offers list and gallery, marks the current one, and keeps the query but not the page" do
    with_request_url "/projects?view=list&page=3&q=lamp" do
      render_inline(Ui::ViewSwitchComponent.new(current: "list"))
    end

    assert_selector ".view-switch[role=group][aria-label='Show as'] a.key", count: 2
    assert_selector "a.key.key--primary[aria-current=true]", text: "List"
    assert_selector "a.key.key--ghost:not([aria-current])[href='/projects?q=lamp&view=gallery']", text: "Gallery"
  end

  test "an unknown view falls back to the list" do
    with_request_url "/projects" do
      render_inline(Ui::ViewSwitchComponent.new(current: "cards"))
    end

    assert_selector "a.key--primary", text: "List"
  end
end
