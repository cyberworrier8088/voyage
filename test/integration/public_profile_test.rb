# frozen_string_literal: true

require "test_helper"

class PublicProfileTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", character_name: "Bramric",
                        character_class: "Wizard", guild: "Thorn",
                        email: "bram@example.com", name: "Real Name")
  end

  test "a stranger with no session can read it" do
    get profile_path("bramric")

    assert_response :success
    assert_select "h1", /Bramric/
  end

  test "the address is not case sensitive" do
    get profile_path("BramRic")

    assert_response :success
  end

  # A profile is a public page, but somebody signed in who follows a link to
  # one is still inside the app and must not lose the way back to it.
  test "a signed-in visitor keeps the sidebar, and a stranger never had one" do
    get profile_path("bramric")

    assert_select ".sidebar__link", count: 0

    sign_in_as(create_user)
    get profile_path("bramric")

    assert_select "a.sidebar__link[href=?]", overview_path
    assert_select "a.sidebar__link[href=?]", projects_path
  end

  # These are minors. Nothing that identifies the person behind the character
  # may be on a page anybody can load.
  test "nothing identifying the person is anywhere on it" do
    get profile_path("bramric")

    assert_no_match(/bram@example\.com/, response.body)
    assert_no_match(/Real Name/, response.body)
    assert_no_match(/#{@user.hca_id}/, response.body)
  end

  test "only approved work is listed" do
    create_shipped_project(user: @user, title: "Still In Review")
    approved = create_shipped_project(user: @user, title: "Got Through")
    approved.approve!(reviewer: create_reviewer, message: "Good.", justification: "It works.")

    get profile_path("bramric")

    assert_select "h3", text: "Got Through"
    assert_no_match(/Still In Review/, response.body)
  end

  # An opted-out page that answered differently from a missing one would turn
  # this route into a way of asking whether somebody is in the program.
  test "an opted-out page is indistinguishable from a name nobody has" do
    @user.update!(profile_public: false)
    get profile_path("bramric")
    opted_out = response.status

    get profile_path("nobody-at-all")

    # The status is the whole of the comparison: both raise the same routing
    # error, and the bodies only differ here because the test environment
    # renders a debug page with the backtrace in it.
    assert_equal opted_out, response.status
    assert_response :not_found
  end

  test "an account with no character has no page" do
    create_user(username: "blank", character_name: nil)

    get profile_path("blank")

    assert_response :not_found
  end

  test "a name that has been renamed away from still finds the page" do
    @user.rename!("corr")

    get profile_path("bramric")

    assert_redirected_to profile_path("corr")
    assert_equal 301, response.status
  end

  test "an old name stops redirecting once the page is switched off" do
    @user.rename!("corr")
    @user.update!(profile_public: false)

    get profile_path("bramric")

    assert_response :not_found
  end

  test "the page carries its own share card rather than the program's" do
    get profile_path("bramric")

    assert_select "meta[property='og:title'][content=?]", "Bramric, Stranger of #{Keep::NAME}"
    assert_select "meta[property='og:url'][content=?]", profile_url("bramric")
    assert_select "meta[name='twitter:card'][content=summary_large_image]"
    # Absolute, because nothing that draws a preview resolves a relative path.
    assert_select "meta[property='og:image']" do |tags|
      assert_match %r{\Ahttps?://}, tags.first["content"]
    end
  end

  test "the share card says nothing about the person either" do
    get profile_path("bramric")

    description = css_select("meta[property='og:description']").first["content"]

    assert_no_match(/bram@example\.com/, description)
    assert_no_match(/Real Name/, description)
    assert_match(/Wizard of Thorn/, description)
  end

  test "a suspended account's page still shows, with a banner saying so" do
    @user.update_column(:suspended_at, Time.current)

    get profile_path(@user.username)

    assert_response :success
    assert_select "body", text: /has been suspended/
  end

  test "an account that was never suspended carries no banner" do
    get profile_path(@user.username)

    assert_response :success
    assert_select "body", { text: /has been suspended/, count: 0 }
  end

  test "a page inside the app falls back to the program's own card" do
    sign_in_as(@user)
    get overview_path

    assert_select "meta[property='og:title'][content=?]", Keep::NAME
  end
end
