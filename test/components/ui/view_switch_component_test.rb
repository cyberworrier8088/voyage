# frozen_string_literal: true

require "test_helper"

class Ui::ViewSwitchComponentTest < ViewComponent::TestCase
  test "offers list and gallery, marks the current one, and keeps the query but not the page" do
    with_request_url "/projects?view=list&page=3&q=lamp" do
      render_inline(Ui::ViewSwitchComponent.new(current: "list"))
    end

    assert_selector ".view-switch[role=group][aria-label='Show as'] a.view-switch__option", count: 2
    assert_selector "a[aria-label=List][aria-current=true]"
    assert_selector "a[aria-label=Gallery]:not([aria-current])[href='/projects?q=lamp&view=gallery']"
  end

  test "an unknown view falls back to the list" do
    with_request_url "/projects" do
      render_inline(Ui::ViewSwitchComponent.new(current: "cards"))
    end

    assert_selector "a[aria-label=List][aria-current=true]"
  end
end
