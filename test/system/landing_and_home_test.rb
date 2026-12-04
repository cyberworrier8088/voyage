# frozen_string_literal: true

require "application_system_test_case"

class LandingAndHomeTest < ApplicationSystemTestCase
  SIZES = { "desktop" => [ 1440, 900 ], "mobile" => [ MobileViewport::WIDTH, MobileViewport::HEIGHT ] }.freeze

  test "a signed-out visitor sees the landing page with its FAQ" do
    SIZES.each do |size, (width, height)|
      page.current_window.resize_to(width, height)
      visit root_path

      assert_selector "h1 img[alt='Hack Club Voyage']"
      assert_field "Your email"
      assert_selector "#dirt summary", text: "Can I join?"
      full_page_screenshot "landing-#{size}"
    end
  end

  test "a signed-out visitor sees the college credit page" do
    SIZES.each do |size, (width, height)|
      page.current_window.resize_to(width, height)
      visit "/college"

      assert_selector "h1", text: "Earn college credit for building projects."
      assert_link "Request credit", href: "https://forms.hackclub.com/college-credit"
      assert_selector "h2", text: "Earning college credit"
      assert_field "Your email"
      assert_selector "#dirt summary", text: "Teacher or educator?"
      full_page_screenshot "college-#{size}"
    end
  end

  test "the journal and Cecil suggest the same next step" do
    user = connected_user(name: "Quirrel")
    project = create_project(user: user, title: "Lumafly Lantern")
    sign_in_as(user)

    SIZES.each do |size, (width, height)|
      page.current_window.resize_to(width, height)
      visit overview_path(book: "home")

      assert_selector ".next-step a.next-step__action[href='#{project_path(project)}']", text: "Open project"
      assert_selector ".cecil__bubble a[href='#{project_path(project)}']", text: "Open project", visible: :all
      screenshot "landing-and-home/journal-#{size}"
    end
  end

  test "the guides list hides its section links on a phone, where they would sit below the guides" do
    Doc.create!(title: "Code of conduct", heading: "Getting started", published: true, public_access: true, body: "Be kind.")

    page.current_window.resize_to(*SIZES.fetch("mobile"))
    visit docs_path
    assert_selector ".doc-card", text: "Code of conduct"
    assert_no_selector "nav[aria-label='Sections']", visible: :visible

    page.current_window.resize_to(*SIZES.fetch("desktop"))
    assert_selector "nav[aria-label='Sections'] a", text: "Getting started"
  end

  private

  def full_page_screenshot(name)
    page.execute_script("document.querySelectorAll('img[loading=lazy]').forEach((img) => { img.loading = 'eager' })")
    assert eventually { page.evaluate_script("[...document.images].every((img) => img.complete)") }
    settle_the_screen
    path = Rails.root.join("tmp/screenshots/landing-and-home/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.driver.browser.save_full_page_screenshot(path.to_s)
  end
end
