# frozen_string_literal: true

require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  # Pinned, because getting it wrong takes sign-in down for everybody instead of
  # degrading anything: Doorkeeper refuses the whole authorization request with
  # `invalid_scope`. The list was established by probing the token endpoint with
  # the real client id, against a deliberately bogus scope as the control (see
  # RESEARCH.md §2). A unit test cannot re-run that probe — the suite has no
  # network — so this guards the list against being "corrected" back to
  # something that reads better and does not work.
  test "we ask Hack Club Auth only for scopes this client is registered for" do
    assert_equal %i[openid email verification_status], HACK_CLUB_OIDC_SCOPES

    # Both are on the provider's community tier and so are a tick-box away on
    # the developer app — but *this* client is not registered for them yet, and
    # each one takes the whole authorization request down with it until it is.
    # Registration first, then this list.
    [ :profile, :slack_id ].each do |unregistered|
      assert_not_includes HACK_CLUB_OIDC_SCOPES, unregistered,
                          "#{unregistered} is not registered for this client and takes sign-in down with it"
    end

    # Registered, and still not asked for: no OIDC claim binds to `scope: :name`,
    # so it only adds "See your name" to the consent screen and returns nothing.
    assert_not_includes HACK_CLUB_OIDC_SCOPES, :name

    # Accepted, and still not ours to ask for when nothing in the app reads them.
    [ :phone, :birthdate, :address ].each do |unused|
      assert_not_includes HACK_CLUB_OIDC_SCOPES, unused
    end
  end

  # The consequence of the above, written down where it will be noticed. The
  # provider binds the `name` claim to the `profile` scope
  # (`hackclub/auth`, `config/initializers/doorkeeper_openid_connect.rb`); no
  # claim is bound to `name`, which is a REST API scope. So this client asks for
  # a scope that cannot produce a claim and every account arrives nameless.
  #
  # Registering `profile` and setting `HACKCLUB_SCOPES` fixes it without a code
  # change, and this test is what should fail when that happens.
  #
  # `email` was the same problem and has been fixed that way already: it is its
  # own scope, it was ticked on 12 Aug 2026, and addresses arrive now. `profile`
  # is the one still outstanding, and it is what carries the name.
  test "no scope we ask for actually carries a name claim" do
    assert_not_includes HACK_CLUB_OIDC_SCOPES, :profile,
                        "profile is the only scope that carries `name`; if it has been " \
                        "registered, set HACKCLUB_SCOPES and update this test"

    assert_includes HACK_CLUB_OIDC_SCOPES, :email,
                    "email is registered and carries the only email claim — and " \
                    "BOOTSTRAP_ADMIN_EMAILS has nothing to match without it"
  end

  # Until a name claim arrives, the character a participant builds on the way in
  # is the only name we have for them — so it has to win.
  test "display name prefers the character over the empty provider claims" do
    user = create_user(name: nil, email: nil, character_name: "Bramwyn")

    assert_equal "Bramwyn", user.display_name

    nameless = create_user(name: nil, email: nil, hca_id: "ident!nameless")

    assert_equal "ident!nameless", nameless.display_name
  end

  test "the home page is public and offers a sign-in" do
    get root_path

    assert_response :success
    # The heading is the Voyage wordmark artwork, so the page's accessible name
    # comes from the image's alt text rather than from set type.
    assert_select "h1 img[alt=?]", "hack club Voyage"
  end

  test "the front gate carries the hearth and exactly one call to action" do
    get root_path

    assert_select "section.hearth[data-controller=?]", "hearth"
    assert_select "pre[data-hearth-target=?]", "canvas"
    # The sparks layer is a separate element on purpose; without it the
    # controller throws on the first frame the pointer emits anything.
    assert_select "pre[data-hearth-target=?]", "sparks"
    # The single control is the whole point of the page. A second one landing
    # here is a design regression, not just an extra link.
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 1
  end

  # The email is not stored anywhere. Its whole job is to reach the provider as
  # `login_hint`, which omniauth_openid_connect reads straight off the request
  # params and puts on the authorize URL, so Hack Club Auth opens with the
  # address already filled in. Rename the field and that silently stops
  # happening: the handshake still works, it just asks for the email twice.
  test "the gate collects an email and hands it to the provider as a login hint" do
    get root_path

    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false" do
      assert_select "input[type=email][name=?][required]", "login_hint"
    end
    assert_select "label[for=?]", "login_hint", text: /free stickers/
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

  # Every flourish in the app can be switched off from one panel, and every one
  # of them arrives switched on. The checkbox is what a visitor sees before any
  # JavaScript runs, so `checked` in the markup is the default — a panel that
  # rendered them unticked and relied on the controller to tick them would show
  # three lies for a frame.
  test "each flourish has a switch, and all of them start on" do
    sign_in_as(create_user)
    get projects_path

    Ui::TitleBarComponent::SWITCHES.each do |key, label, _|
      # `message:` and not a trailing string: assert_select reads a bare String
      # after the substitutions as the text the element must have, so a helpful
      # failure message becomes a second assertion that always fails.
      assert_select "input[type=checkbox][name=?][checked=checked][data-menu-setting-param=?]",
                    key, key, message: "no switch for #{label.inspect}"
    end
  end

  # The curtain is scenery over a navigation, and a screen reader hearing about
  # the journey as well as the destination hears about it twice.
  test "the curtain is on every page, and says nothing to anyone reading aloud" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".curtain[data-controller=curtain][aria-hidden=true]" do
      assert_select ".curtain__errand"
    end
  end

  # The reset key wipes the database. It belongs to a developer looking at a
  # local copy and nobody else, so its absence everywhere else is the thing
  # worth pinning: the route is not drawn outside development, and a settings
  # panel that offered the button would raise on the missing path helper rather
  # than render a dead one.
  test "the reset key is nowhere to be found outside development" do
    assert_not Rails.application.routes.url_helpers.respond_to?(:dev_reset_path),
               "the reset route is drawn in #{Rails.env}"

    sign_in_as(create_user)
    get projects_path

    assert_select "div[role=dialog][aria-label=?]", "Settings" do
      assert_select "form", count: 0
      assert_select "*", text: /Reset the database/, count: 0
    end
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
    assert_select "section.hearth h1 img.hearth__wordmark"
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

  test "the notice key is always in the corner, and says so when there is nothing" do
    get root_path

    assert_select "button[aria-label=?]", "Patch notes"
    assert_select "div[role=dialog][aria-label=?]", "Patch notes", text: /Nothing to report/
    # No stamp, so nothing for the browser to compare against: no dot, and the
    # panel does not open itself.
    assert_select ".menu-bar[data-menu-notes-stamp-value=?]", ""

    Setting.current.update!(patch_notes: "The gates open Friday.")
    get root_path

    assert_select "div[role=dialog][aria-label=?]", "Patch notes", text: /gates open Friday/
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

  # A brand new account has nothing to show on a submissions list, so it lands
  # in the way in rather than on an empty page with no obvious next move.
  test "signing in creates a user and starts them on the way in" do
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(
      uid: "ident!newcomer", email: "new@example.com", name: "Newcomer", slack_id: "U9"
    )

    assert_difference "User.count", 1 do
      get "/auth/hack_club/callback"
    end

    assert_redirected_to onboarding_path(step: "character")
    user = User.find_by(hca_id: "ident!newcomer")

    assert_equal "U9", user.slack_id
    assert_not user.onboarded?

    follow_redirect!

    assert_response :success
  end

  test "signing in an established participant lands on their submissions" do
    user = create_user(hca_id: "ident!established")
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id)

    get "/auth/hack_club/callback"

    assert_redirected_to projects_path
  end

  # `sign_in` rotates the session id, which used to take `return_to` with it,
  # so a visitor bounced off a deep link was always dropped on their
  # submissions instead of the page they had asked for.
  test "a visitor bounced off a deep link is returned to it after signing in" do
    user = create_user
    get new_project_path

    assert_redirected_to root_path

    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id)
    get "/auth/hack_club/callback"

    assert_redirected_to new_project_path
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

  # One address, two screens. The gate is for people who are not in yet; the
  # moment there is a save file it is the overworld instead, because the first
  # thing anybody sees after signing in should not be the screen they have just
  # come through.
  test "a signed-in visitor gets the overview rather than the gate" do
    sign_in_as(create_user)
    get root_path

    assert_response :success
    assert_select ".overview img.overview__map"
    assert_select "nav.rail a", count: 3
    # And nothing of the gate: no hearth, and above all no sign-in form put in
    # front of somebody who is already signed in.
    assert_select "section.hearth", count: 0
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 0
    assert_select "input[name=?]", "login_hint", count: 0
  end

  # The gate is a landing page with nowhere to go but its own button. The
  # overview is inside the app, so it keeps the signpost — it is the screen
  # everything else has to be reachable from.
  test "the overview keeps the signpost the gate does without" do
    sign_in_as(create_user)
    get root_path

    assert_select "aside", minimum: 1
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
