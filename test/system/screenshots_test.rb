# frozen_string_literal: true

require "application_system_test_case"
require_relative "../page_walk"

class ScreenshotsTest < ApplicationSystemTestCase
  include PageWalk

  setup { build_world }

  test "every public page paints" do
    walk(PUBLIC, "public")
  end

  test "every participant page paints" do
    sign_in_as(@maker)
    walk(PARTICIPANT, "maker")
  end

  test "every staff page paints" do
    sign_in_as(@admin)
    walk(STAFF, "admin")
  end

  test "the onboarding stage paints" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")
    sign_in_as(newcomer)
    visit onboarding_path(step: Onboarding::STEPS.first)

    assert_selector ".scene__box.plate"
    snap "onboarding-scene"
  end

  private

  def walk(pages, who)
    pages.each do |name, path|
      forget_list_view
      visit instance_exec(&path)

      assert_no_selector ".exception", visible: :all
      assert_selector "h1, .headline, .plate", minimum: 1
      snap "#{who}-#{name}"
    end
  end

  def snap(name)
    settle_the_screen
    path = Rails.root.join("tmp/screenshots/pages/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end
end
