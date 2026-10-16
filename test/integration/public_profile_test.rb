# frozen_string_literal: true

require "test_helper"

class PublicProfileTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric",
                        experience_level: "experienced", guild: "Thorn",
                        email: "bram@example.com", name: "Real Name")
  end

  test "a stranger with no session can read it" do
    get profile_path("bramric")

    assert_response :success
    assert_select "h1", /@bramric/
    assert_select "[data-controller=share][data-share-card-value^=?] button[data-action='share#copyCard']",
                  profile_card_path("bramric")
  end

  test "a new account gets a sigil that shows behind the card" do
    assert_includes User::SIGILS, @user.sigil

    get profile_path("bramric")

    assert_select "svg.profile-card__sigil[aria-hidden=true] image[href*=?]", "landing/#{@user.sigil}"
  end

  test "the address is not case sensitive" do
    get profile_path("BramRic")

    assert_response :success
  end

  test "nothing identifying the person is anywhere on it" do
    get profile_path("bramric")

    assert_no_match(/bram@example\.com/, response.body)
    assert_no_match(/Real Name/, response.body)
    assert_no_match(/#{@user.hca_id}/, response.body)
  end

  test "the circuit panel leaves out hidden members" do
    shown = create_user(username: "elderbug")
    banned = create_user(username: "tiso")
    suspended = create_user(username: "millibelle")
    create_circuit(@user, shown, banned, suspended)
    banned.update_column(:hackatime_trust_level, User::HACKATIME_BANNED_LEVEL)
    suspended.update_column(:suspended_at, Time.current)

    get profile_path("bramric")

    assert_select "[data-testid=profile-circuit]", text: /@elderbug/
    assert_select "[data-testid=profile-circuit]", text: /@tiso|@millibelle/, count: 0
  end

  test "only approved work is listed" do
    create_shipped_project(user: @user, title: "Still In Review")
    approved = create_shipped_project(user: @user, title: "Got Through")
    approved.approve!(reviewer: create_reviewer, message: "Good.", justification: "It works.")

    get profile_path("bramric")

    assert_select "h3", text: "Got Through"
    assert_no_match(/Still In Review/, response.body)
  end

  test "a name that has been renamed away from still finds the page" do
    @user.rename!("corr")

    get profile_path("bramric")

    assert_redirected_to profile_path("corr")
    assert_equal 301, response.status
  end

  test "the page carries its own share card rather than the program's" do
    get profile_path("bramric")

    assert_select "meta[property='og:title'][content=?]", "@bramric · #{Keep::NAME}"
    assert_select "meta[property='og:url'][content=?]", profile_url("bramric")
    assert_select "meta[name='twitter:card'][content=summary_large_image]"
    assert_select "meta[property='og:image']" do |tags|
      assert_match %r{\Ahttps?://}, tags.first["content"]
    end
  end

  test "the share card says nothing about the person either" do
    get profile_path("bramric")

    description = css_select("meta[property='og:description']").first["content"]

    assert_no_match(/bram@example\.com/, description)
    assert_no_match(/Real Name/, description)
    assert_match(/coins? earned/, description)
    assert_no_match(/experienced/, description)
  end

  test "a suspended account's page is gone for everyone but admins, who see a banner" do
    @user.update_column(:suspended_at, Time.current)

    get profile_path(@user.username)

    assert_response :not_found

    sign_in_as(create_user(admin: true))
    get profile_path(@user.username)
    assert_select "body", text: /has been suspended/
  end
end
