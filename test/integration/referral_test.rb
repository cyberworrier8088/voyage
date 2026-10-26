# frozen_string_literal: true

require "test_helper"

class ReferralTest < ActionDispatch::IntegrationTest
  setup do
    @referrer = create_user(username: "bramric")
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
  end

  test "a visitor from a referral link sees who referred them" do
    create_user(username: "quirrel")

    get root_path(ref: "bramric")

    assert_response :success
    assert_select "dialog#referral" do
      assert_select "h2", text: "@bramric wants you to join them on #{Keep::NAME}!"
      assert_select "img[src=?]", @referrer.portrait_url
      assert_select "button[type=submit]", text: "Join @bramric and 1 other voyager"
    end
    File.write(Rails.root.join("tmp/screenshots/referral_landing.html"), response.body)
  end

  test "an unknown or hidden referrer shows no modal" do
    create_user(username: "hidden", suspended_at: Time.current)

    get root_path(ref: "nobody")
    assert_select "dialog#referral", count: 0

    get root_path(ref: "hidden")
    assert_select "dialog#referral", count: 0
  end

  test "a new member who signed up from a referral link is recorded as referred" do
    get root_path(ref: "bramric")
    newcomer = User.new(hca_id: "hca-newcomer", email: "new@example.com", name: "Newcomer")

    sign_in_as(newcomer)

    assert_equal @referrer, User.find_by!(hca_id: "hca-newcomer").referrer
  end

  test "the invite link also records the referrer" do
    get invite_path("bramric")

    sign_in_as(User.new(hca_id: "hca-invitee", email: "invitee@example.com", name: "Invitee"))

    assert_equal @referrer, User.find_by!(hca_id: "hca-invitee").referrer
  end

  test "an existing member signing in from a referral link is not re-attributed" do
    existing = create_user(username: "hornet")

    get root_path(ref: "bramric")
    sign_in_as(existing)

    assert_nil existing.reload.referrer
  end

  test "the referrer survives the email form and onboarding steps before sign-in" do
    get root_path(ref: "bramric")
    post start_onboarding_path, params: { email: "new@example.com" }
    follow_redirect!

    sign_in_as(User.new(hca_id: "hca-onboarder", email: "new@example.com", name: "Onboarder"))

    assert_equal @referrer, User.find_by!(hca_id: "hca-onboarder").referrer
  end

  test "a member sees how many people they referred in their settings only" do
    2.times { create_user(referrer: @referrer) }

    sign_in_as(@referrer)
    get settings_path
    assert_select "[data-testid=referral-count]", text: /2 people/
    File.write(Rails.root.join("tmp/screenshots/referral_settings.html"), response.body)

    get profile_path("bramric")
    assert_select "[data-testid=referral-count]", count: 0
    assert_no_match(/2 people/, response.body)
  end

  test "an admin sees who referred a user and how many they referred" do
    referred = create_user(username: "hornet", referrer: @referrer)
    create_user(referrer: @referrer)

    sign_in_as(create_user(admin: true))
    get admin_user_path(@referrer)
    assert_select "[data-testid=referral-count]", text: "2"

    get admin_user_path(referred)
    assert_select "a[href=?]", admin_user_path(@referrer), text: "@bramric"
  end

  test "the owner sees their referral link on their profile and others do not" do
    sign_in_as(@referrer)
    get profile_path("bramric")

    assert_select "[data-testid=referral-link] [data-clipboard-target=source]", text: root_url(ref: "bramric")
    File.write(Rails.root.join("tmp/screenshots/referral_profile.html"), response.body)

    sign_in_as(create_user(username: "zote"))
    get profile_path("bramric")

    assert_select "[data-testid=referral-link]", count: 0
  end
end
