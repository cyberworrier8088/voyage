# frozen_string_literal: true

require "application_system_test_case"

module FormsAndLabelsScreens
  def create_member
    create_veteran(
      name: "Wilhelmina Featherstonehaugh-Abernathy", address_first_name: "Wilhelmina",
      address_last_name: "Featherstonehaugh-Abernathy", address_line_1: "Flat 14, Lighthouse Keeper's Cottage",
      address_line_2: "Old Harbour Road, Upper Saltmarsh", city: "Kingsbridge", state: "Devon",
      postal_code: "TQ7 1AA", country: "GB"
    )
  end

  def create_prize_for(member)
    patch = ShopItem.create!(name: "Kiverian patch", status: :campaign_only)
    campaign = create_published_campaign(region_id: 1)
    campaign.steps.second.update!(position: 3)
    prize = campaign.steps.create!(position: 2, kind: :prize, prize_item: patch)
    CampaignEnrollment.start!(user: member, campaign: campaign)
    create_released_project(user: member)
    prize
  end

  def center(element)
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", element)
  end

  def capture_forms(label)
    member = create_member
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    item.shop_item_regions.create!(region: :uk, hours: 1)
    create_prize_for(member)
    project = create_project(user: member, title: "Calculator synth")
    devlog = create_devlog(project)
    devlog.media.attach(screenshot_upload)
    sign_in_as member

    visit settings_path(tab: "profile")
    assert_text "Flat 14, Lighthouse Keeper's Cottage"
    center(find_field("Phone"))
    screenshot "forms-and-labels/settings_#{label}"

    visit shop_item_path(item, region: "uk")
    click_on "Purchase"
    assert_text "Old Harbour Road, Upper Saltmarsh"
    screenshot "forms-and-labels/checkout_#{label}"
    click_on "Ship here"
    assert_field "Note for staff (optional)"
    screenshot "forms-and-labels/checkout_note_#{label}"

    visit "/map/1"
    within(".campaign-scene__card--ready") { assert_button "Claim Kiverian patch" }
    center(find_button("Claim Kiverian patch"))
    screenshot "forms-and-labels/prize_claim_#{label}"

    visit edit_project_devlog_path(project, devlog)
    assert_text "Choosing new files replaces the current ones."
    screenshot "forms-and-labels/devlog_edit_#{label}"
  end
end

class FormsAndLabelsTest < ApplicationSystemTestCase
  include FormsAndLabelsScreens

  test "an unsaved bio prompts before the phone Save leaves the page" do
    member = create_member
    sign_in_as member
    visit settings_path(tab: "profile")

    fill_in "About you", with: "I build tiny synths out of old calculators."
    dismiss_confirm("Leave without saving your changes?") do
      find_field("Phone").ancestor("form").click_button("Save")
    end

    assert_field "About you", with: "I build tiny synths out of old calculators."
    assert_nil member.reload.bio
  end

  test "Decline on a prize claim declines the prize instead of claiming it" do
    member = create_member
    prize = create_prize_for(member)
    sign_in_as member
    visit "/map/1"

    within(".campaign-scene__card--ready") do
      accept_confirm("Decline Kiverian patch? This can't be undone.") { click_on "Decline" }
    end

    assert_no_selector ".campaign-scene__card--ready"
    completion = member.campaign_enrollments.sole.step_completions.find_by!(campaign_step: prize)
    assert completion.reward_declined_at.present?
    assert_empty member.shop_orders
  end

  test "settings, checkout, a prize claim and devlog edit at desktop width" do
    page.current_window.resize_to(1440, 900)
    capture_forms("desktop")
  end
end

class FormsAndLabelsPhoneTest < ApplicationSystemTestCase
  include FormsAndLabelsScreens

  # Firefox won't shrink a window below 500px, so phones are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  test "settings, checkout, a prize claim and devlog edit at phone width" do
    capture_forms("phone")
  end
end
