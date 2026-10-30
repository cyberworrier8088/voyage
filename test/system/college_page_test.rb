# frozen_string_literal: true

require "application_system_test_case"

class CollegePageTest < ApplicationSystemTestCase
  test "a signed-out visitor sees the college credit page" do
    visit "/college"

    assert_selector "h1", text: "Build real projects. Maybe earn college credit."
    assert_link "Request credit", href: "https://forms.hackclub.com/college-credit"
    assert_selector "h2", text: "Earning college credit"
    assert_field "Your email"
    full_page_screenshot "college_desktop"

    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit "/college"
    full_page_screenshot "college_mobile"
  end

  private

  def full_page_screenshot(name)
    page.execute_script("document.querySelectorAll('img[loading=lazy]').forEach((img) => { img.loading = 'eager' })")
    assert eventually { page.evaluate_script("[...document.images].every((img) => img.complete)") }
    settle_the_screen
    path = Rails.root.join("tmp/screenshots/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.driver.browser.save_full_page_screenshot(path.to_s)
  end
end
