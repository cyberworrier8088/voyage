# frozen_string_literal: true

require "application_system_test_case"

class VoyagePromoTest < ApplicationSystemTestCase
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")
    @doc = Doc.create!(title: "Code of conduct", heading: "Getting started", published: true,
                       public_access: true, body: "Be kind.")
  end

  test "signed-out visitors see the promo on every public page" do
    visit docs_path
    assert_selector ".voyage-promo", text: /built on voyage/i
    screenshot "voyage-promo/guides"

    visit doc_path(@doc)
    assert_selector ".voyage-promo"
    screenshot "voyage-promo/guide"

    visit project_path(@project)
    assert_selector ".voyage-promo"
    screenshot "voyage-promo/project"

    visit profile_path(@owner.username)
    assert_selector ".voyage-promo"
    screenshot "voyage-promo/profile"

    page.driver.browser.manage.window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit project_path(@project)
    assert_selector ".voyage-promo"
    screenshot "voyage-promo/project-mobile"
  end

  test "the landing page and signed-in pages have no promo" do
    visit root_path
    assert_no_selector ".voyage-promo"

    sign_in_as @owner
    visit project_path(@project)
    assert_no_selector ".voyage-promo"
  end
end
