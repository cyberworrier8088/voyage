# frozen_string_literal: true

require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  test "the home page is public and offers a sign-in" do
    get root_path

    assert_response :success
    assert_select "h1", text: /#{Keep::NAME}/
  end

  test "the front gate carries the hearth and exactly one call to action" do
    get root_path

    assert_select "section.hearth[data-controller=?]", "hearth"
    assert_select "pre[data-hearth-target=?]", "canvas"
    # The sparks layer is a separate element on purpose; without it the
    # controller throws on the first frame the pointer emits anything.
    assert_select "pre[data-hearth-target=?]", "sparks"
    # The single button is the whole point of the page — a second one landing
    # here is a design regression, not just an extra link.
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 1
  end

  # The failure this guards against is invisible: with Turbo left on, the
  # button submits over fetch, the request phase's 302 to the provider is
  # cross-origin, fetch cannot hand it back to the page, and Turbo drops it.
  # Nothing errors, nothing navigates, and clicking sign-in does nothing at
  # all. See ApplicationHelper#provider_button_options.
  test "every sign-in button opts out of Turbo so the provider redirect is followed" do
    get root_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false"

    sign_in_as(create_user)
    get projects_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hackatime"), "false"
  end

  # The keys are furniture a visitor meets on the way in, so they have to still
  # be in the same corner once that visitor is signed in.
  test "the glyph keys follow the visitor onto every signed-in page" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".menu-bar button[aria-label=?]", "How it works"
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".menu-bar div[role=dialog][aria-label=?]", "Settings"
  end

  test "a flash renders as a dismissable notification rather than inline" do
    # Signing in leaves a "Welcome" notice on the page it lands on.
    sign_in_as(create_user, name: "Hornet")

    # The point of the change: it is pinned to the corner, not pushed into the
    # document where it shoves the page down around whatever is being read.
    assert_select "main .toast", count: 0
    assert_select ".toast-stack .toast", text: /Welcome/
    assert_select ".toast button[aria-label=?]", "Dismiss notification"
  end

  test "the front gate is a main menu, not a marketing page" do
    get root_path

    # A game menu has one button and no sales copy. The three steps moved
    # behind the ? key; nothing on the page restates them.
    assert_select "section.hearth h1", text: Keep::NAME
    assert_select "button[aria-label=?]", "Settings"
    assert_select "button[aria-label=?]", "How it works"
    assert_select "div[role=dialog][aria-label=?]", "How it works"
  end

  # The dimmer is not decoration: the artwork is pale pink and the flame's own
  # gradient runs to near-white at its base, so without it the two cancel out
  # and there is no visible fire at all.
  test "the front gate is painted on the hero art behind a dimmer" do
    get root_path

    assert_select "section.hearth .hearth__scene img[src=?]", "/hero.jpg"
    assert_select "section.hearth .hearth__dim"
  end

  test "the front gate scrolls down into the marchlands" do
    get root_path

    assert_select "section#marchlands img.marchlands__map"
    assert_select "section#marchlands article.parchment", text: /beasts came down/
  end

  test "the notice bell only exists once there are patch notes" do
    get root_path

    assert_select "button[aria-label=?]", "Patch notes", count: 0

    Setting.current.update!(patch_notes: "The gates open Friday.")
    get root_path

    assert_select "button[aria-label=?]", "Patch notes"
    assert_select "div[role=dialog][aria-label=?]", "Patch notes"
    assert_select ".menu-bar[data-menu-notes-stamp-value=?]",
                  Setting.current.patch_notes_published_at.to_i.to_s
  end

  test "the home page has no sidebar" do
    get root_path

    assert_select "aside", count: 0
  end

  test "every signed-in page does have the sidebar" do
    sign_in_as(create_user)
    get projects_path

    assert_select "aside nav[aria-label=?]", "Main"
  end

  test "signing in creates a user and lands on their submissions" do
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(
      uid: "ident!newcomer", email: "new@example.com", name: "Newcomer", slack_id: "U9"
    )

    assert_difference "User.count", 1 do
      get "/auth/hack_club/callback"
    end

    assert_redirected_to projects_path
    user = User.find_by(hca_id: "ident!newcomer")

    assert_equal "U9", user.slack_id

    follow_redirect!

    assert_response :success
  end

  test "signing in a second time re-finds the existing user" do
    user = create_user(hca_id: "ident!returning")

    assert_no_difference "User.count" do
      sign_in_as(user)
    end
  end

  test "a failed callback does not create a session" do
    OmniAuth.config.mock_auth[:hack_club] = :invalid_credentials

    get "/auth/hack_club/callback"
    follow_redirect! while response.redirect?

    assert_response :success
    # Still signed out, so protected pages remain closed.
    get projects_path

    assert_redirected_to root_path
  end

  test "protected pages redirect a signed-out visitor" do
    get projects_path

    assert_redirected_to root_path

    get new_project_path

    assert_redirected_to root_path
  end

  test "signing out clears the session" do
    sign_in_as(create_user)
    get projects_path

    assert_response :success

    delete sign_out_path

    assert_redirected_to root_path

    get projects_path

    assert_redirected_to root_path
  end

  test "a signed-in visitor is sent from the home page to their submissions" do
    sign_in_as(create_user)
    get root_path

    assert_redirected_to projects_path
  end

  test "connecting Hackatime stores the token against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash(uid: "77", token: "ht_live")
    get "/auth/hackatime/callback"

    assert_redirected_to projects_path
    user.reload

    assert_equal "77", user.hackatime_user_id
    assert_equal "ht_live", user.hackatime_access_token
    assert user.hackatime_connected?
  end

  test "disconnecting Hackatime clears the token" do
    user = connected_user
    sign_in_as(user)

    delete hackatime_connection_path

    assert_not user.reload.hackatime_connected?
  end

  test "the Hackatime callback does nothing for a signed-out visitor" do
    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash

    get "/auth/hackatime/callback"

    assert_redirected_to root_path
  end
end
