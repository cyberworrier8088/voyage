# frozen_string_literal: true

require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  # Pinned to a value verified against the real client id (RESEARCH.md §2):
  # Doorkeeper rejects the whole auth request with `invalid_scope` if this is
  # wrong, and the suite has no network to re-probe it. Tests the default
  # (not HACK_CLUB_OIDC_SCOPES, which HACKCLUB_SCOPES can override per env).
  test "we ask Hack Club Auth only for scopes this client is registered for" do
    assert_equal %w[openid email verification_status], HACK_CLUB_OIDC_DEFAULT_SCOPES

    # Not registered for this client yet; requesting them takes down the whole
    # auth request until they are.
    [ "profile", "slack_id" ].each do |unregistered|
      assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, unregistered,
                          "#{unregistered} is not registered for this client and takes sign-in down with it"
    end

    # Registered but no OIDC claim binds to `scope: :name`, so it returns nothing.
    assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "name"

    # birthdate/address are read (Airtable export) but only via HACKCLUB_SCOPES
    # on registrations that grant them, not the default. phone reads nothing.
    [ "phone", "birthdate", "address" ].each do |absent|
      assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, absent
    end
  end

  # HACKCLUB_SCOPES only adds to the default, never subtracts. Losing email
  # this way is silent: sign-in still succeeds with a null-email account.
  test "the configured scopes always carry the default ones" do
    assert_equal [], HACK_CLUB_OIDC_DEFAULT_SCOPES.map(&:to_sym) - HACK_CLUB_OIDC_SCOPES
  end

  test "a scope is asked for once however often it is listed" do
    assert_equal HACK_CLUB_OIDC_SCOPES.uniq, HACK_CLUB_OIDC_SCOPES
  end

  # The provider binds the `name` claim to the `profile` scope
  # (config/initializers/doorkeeper_openid_connect.rb), not to a `name`
  # scope, so accounts arrive nameless until `profile` is registered and set
  # via HACKCLUB_SCOPES. `email` had the same issue, fixed 2026-08-12.
  test "no scope we ship with actually carries a name claim" do
    assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "profile",
                        "profile is the only scope that carries `name`; if it has been " \
                        "registered, set HACKCLUB_SCOPES and update this test"

    assert_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "email",
                    "email is registered and carries the only email claim, and " \
                    "BOOTSTRAP_ADMIN_EMAILS has nothing to match without it"
  end

  test "display name prefers the character over the empty provider claims" do
    user = create_user(name: nil, email: nil, character_name: "Bramwyn")

    assert_equal "Bramwyn", user.display_name

    nameless = create_user(name: nil, email: nil, hca_id: "ident!nameless")

    assert_equal "ident!nameless", nameless.display_name
  end

  test "the home page is public and offers a sign-in" do
    get root_path

    assert_response :success
    # Accessible name comes from the wordmark image's alt text, not set type.
    assert_select "h1 img[alt=?]", "hack club Voyage"
  end

  test "the front gate carries the hearth and exactly one call to action" do
    get root_path

    assert_select "section.hearth[data-controller=?]", "hearth"
    assert_select "pre[data-hearth-target=?]", "canvas"
    # Sparks layer is separate: without it the controller throws on the
    # first pointer-move frame.
    assert_select "pre[data-hearth-target=?]", "sparks"
    # Exactly one CTA (opens onboarding) plus the sign-in link; no second
    # sign-in form on this page.
    assert_select "a[href=?]", onboarding_path(step: Onboarding::FIRST_STEP), count: 1
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 1
  end

  # The email field isn't stored; it's read by omniauth_openid_connect off the
  # request params as `login_hint` and put on the authorize URL, so renaming
  # the field silently breaks that (handshake still works, just re-asks).
  test "the last screen of onboarding collects an email and hands it to the provider as a login hint" do
    patch onboarding_path(step: "character"),
          params: { user: { character_name: "Bramwyn", character_class: "Wizard" } }
    post accept_onboarding_path(step: "first_project")
    get onboarding_path(step: "first_project")

    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false" do
      assert_select "input[type=email][name=?][required]", "login_hint"
    end
    assert_select "label[for=?]", "login_hint"
  end

  test "the gate leads into onboarding, and offers sign-in to anybody who has been here" do
    get root_path

    assert_select "a[href=?]", onboarding_path(step: Onboarding::FIRST_STEP)
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false"
  end

  # With Turbo on, the cross-origin 302 to the provider can't be handed back
  # by fetch, so Turbo silently drops it and sign-in does nothing. See
  # ApplicationHelper#provider_button_options.
  test "every sign-in button opts out of Turbo so the provider redirect is followed" do
    get root_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false"

    sign_in_as(create_user)
    get profile_settings_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hackatime"), "false"
  end

  # No visible caption on these three (row layout), so aria-label is their
  # only accessible name.
  test "the glyph links follow the visitor onto every signed-in page" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".menu-bar button[aria-label=?]", "How it works"
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".menu-bar div[role=dialog][aria-label=?]", "Settings"
  end

  # Markup must render each switch in its actual default state (not corrected
  # by JS later), since that's what a no-JS visitor sees permanently.
  test "each flourish has a switch, drawn in the state it will be in" do
    sign_in_as(create_user)
    get projects_path

    Ui::SidebarComponent::SWITCHES.each do |key, label, _, default_on|
      # Must use `message:` kwarg, not a trailing string — assert_select reads
      # a bare trailing String as required element text, not a failure message.
      assert_select "input[type=checkbox][name=?][data-menu-setting-param=?]",
                    key, key, message: "no switch for #{label.inspect}"

      assert_select "input[type=checkbox][name=?][checked=checked]", key,
                    count: default_on ? 1 : 0,
                    message: "#{label.inspect} should start #{default_on ? "on" : "off"}"
    end
  end

  # Asserted by name (not left to the loop above) so removing sound's default
  # from SWITCHES fails loudly instead of quietly making the app audible.
  test "sound starts off, and it is the only one that does" do
    off = Ui::SidebarComponent::SWITCHES.reject { |_, _, _, default_on| default_on }

    assert_equal [ "sound" ], off.map(&:first)
  end

  test "the curtain is on every page, and says nothing to anyone reading aloud" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".curtain[data-controller=curtain][aria-hidden=true]" do
      assert_select ".curtain__errand"
    end
  end

  # dev-only route: unrouted outside development, so a stray render would
  # raise on the missing path helper rather than show a dead button.
  test "the reset button is nowhere to be found outside development" do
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
    sign_in_as(create_user, name: "Hornet")

    assert_select "main .toast", count: 0
    assert_select ".toast-stack .toast", text: /Welcome/
    assert_select ".toast button[aria-label=?]", "Dismiss notification"
  end

  test "the front gate is a main menu, not a marketing page" do
    get root_path

    assert_select "section.hearth h1 img.hearth__wordmark"
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".menu-bar button[aria-label=?]", "How it works"
    assert_select "div[role=dialog][aria-label=?]", "How it works"
  end

  # The dimmer isn't decoration: the artwork is pale pink and the flame
  # gradient runs to near-white, so without it the fire is invisible.
  test "the front gate is painted on the hero art behind a dimmer" do
    get root_path

    assert_select "section.hearth .hearth__scene img[src=?][srcset][width][height]",
                  Keep.hero_url
    assert_select "section.hearth .hearth__dim"
  end

  # `allow_browser versions: :modern` already guarantees WebP support, so a
  # WebP-only image (no fallback) is safe here.
  test "the front gate's art is local, and none of it is a legacy format" do
    get root_path

    assert_select "img" do |images|
      assert_predicate images, :any?
      images.each do |img|
        src = img["src"]

        assert_match(/\A\//, src, "#{src} is not served from this origin")
        assert_no_match(/\.(jpe?g|png)\z/i, src, "#{src} is a legacy raster format")
      end
    end
  end

  # Regression guard: an `@import` at fonts.googleapis.com used to leak a
  # third-party request. Fonts now live in app/assets/fonts/.
  test "no page reaches out to another host for an asset" do
    get root_path

    assert_select "link[href^=?]", "http", count: 0
    assert_select "script[src^=?]", "http", count: 0

    # Check both spellings: Tailwind's build rewrites `@import url("…")` to
    # bare `@import "…"`, so checking only the url() form misses it.
    # License banner comment is the one allowed external URL, stripped here.
    css = Rails.application.assets.load_path.find("tailwind.css").content.gsub(%r{/\*.*?\*/}m, "")

    assert_no_match %r{@import\s+(url\()?["']?https?://}, css
    assert_no_match %r{url\(["']?https?://}, css
  end

  test "the front gate scrolls down into the marchlands" do
    get root_path

    assert_select "section#marchlands img.marchlands__map"
    assert_select "section#marchlands article.parchment", text: /We need builders/
  end

  test "the notice button is always in the corner, and says so when there is nothing" do
    get root_path

    assert_select ".menu-bar button[aria-label=?]", "Patch notes"
    assert_select "div[role=dialog][aria-label=?]", "Patch notes", text: /Nothing to report/
    # No stamp means nothing for the browser to compare, so no unread dot.
    assert_select ".sidebar-root[data-menu-notes-stamp-value=?]", ""

    Setting.current.update!(patch_notes: "The gates open Friday.")
    get root_path

    assert_select "div[role=dialog][aria-label=?]", "Patch notes", text: /gates open Friday/
    assert_select ".sidebar-root[data-menu-notes-stamp-value=?]",
                  Setting.current.patch_notes_published_at.to_i.to_s
  end

  # `body:has(.sidebar)` reserves the layout lane; omitting .sidebar here
  # avoids an empty 5rem strip on the edge-to-edge gate.
  test "the front gate has no sidebar, and the corner regardless" do
    get root_path

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button", count: 3
  end

  # Same `sidebar_links?` lever onboarding uses.
  test "the front gate has no sidebar signed in either" do
    sign_in_as(create_user)
    get root_path

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button", count: 3
    assert_select ".account__pill"
    assert_select ".account form[action=?]", sign_out_path
  end

  test "every signed-in page carries the destinations in the same sidebar" do
    # create_veteran, not create_user: a locked link renders as a span, and
    # this test asserts the shape of an *opened* sidebar (locked has its own test).
    sign_in_as(create_veteran)
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main" do
      assert_select "a .sidebar__name", text: "Projects"
      assert_select "a .sidebar__name", text: "Inventory"
    end
    assert_select ".sidebar a[href=?]", overview_path
    assert_select ".account form[action=?] input[name=_method][value=?]", sign_out_path, "delete"
  end

  test "the sidebar draws art for the destinations that have it and glyphs for the rest" do
    sign_in_as(create_veteran)
    get projects_path

    assert_select ".sidebar__link img.sidebar__art[src=?]", "/submissions.webp"
    assert_select ".sidebar__link img.sidebar__art[src=?]", "/inventory.webp"
    assert_select ".sidebar__link img.sidebar__art[src=?]", "/leaderboard.webp"

    # Decorative: caption is already the link's accessible name.
    assert_select "img.sidebar__art[alt=?]", ""

    assert_select ".sidebar__home" do
      assert_select ".sidebar__glyph", text: "⚜"
    end
  end

  # A stray `.card` on an art link is a silent failure: it just reads as a
  # heavier link, and `.card.lift:focus-visible` swaps the focus outline for
  # a card edge the art link doesn't have.
  test "an art link is the art, with no card under it" do
    sign_in_as(create_veteran)
    get projects_path

    assert_select ".sidebar__link--art", 3
    assert_select ".sidebar__link--art.card", count: 0
    # Glyph links (wordmark + unpainted shop link) keep their cards.
    assert_select ".sidebar__link.card", 2
  end

  # Role-locked links are asserted as a second named nav (not just a
  # decorative divider) so a screen reader gets the same distinction sighted
  # users get from the rule.
  test "the sidebar keeps the role-locked destinations behind a line of their own" do
    sign_in_as(create_user(role: :admin))
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main" do
      assert_select "a[href=?]", projects_path
      assert_select "a[href=?]", admin_root_path, count: 0
    end
    assert_select ".sidebar nav[aria-label=?]", "Staff" do
      assert_select "a[href=?]", admin_root_path
      # Review lives as a card on the overview, not a sidebar link.
      assert_select "a[href=?]", review_root_path, count: 0
    end
  end

  # Both halves of the app have a "projects" controller, so matching by
  # controller name alone would also light up the participant link here.
  test "the participant link is not lit while the reader is in the review panel" do
    project = create_shipped_project
    sign_in_as(create_reviewer)

    get review_project_path(project)

    assert_select ".sidebar a[href=?][aria-current]", projects_path, count: 0
    assert_select ".sidebar a[href=?][aria-current=?]", admin_root_path, "page"
  end

  test "a participant's sidebar is one group with no line in it" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main"
    assert_select ".sidebar nav[aria-label=?]", "Staff", count: 0
    assert_select ".sidebar .sidebar__rule", count: 1
  end

  test "onboarding drops the sidebar but keeps the corners" do
    sign_in_as(create_user(onboarding_step: 0))
    get onboarding_path(Onboarding::FIRST_STEP)

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".account form[action=?]", sign_out_path
  end

  test "signing in creates a user and starts them on onboarding" do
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

  test "signing in an established participant lands on the overview" do
    user = create_user(hca_id: "ident!established")
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id)

    get "/auth/hack_club/callback"

    assert_redirected_to overview_path
  end

  # Regression guard: `sign_in` rotates the session id, which used to drop
  # `return_to` along with it.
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

  test "the gate's one control becomes a link once you are signed in" do
    sign_in_as(create_user)
    get root_path

    assert_response :success
    assert_select "section.hearth"
    assert_select "a[href=?]", overview_path, text: /enter/
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 0
    assert_select "input[name=?]", "login_hint", count: 0
  end

  # Regression guard: the home page used to own its own right-edge sidebar
  # and dialog; those moved to the shared layout sidebar.
  test "the home page no longer carries furniture of its own" do
    sign_in_as(create_veteran)
    get overview_path

    assert_select ".overview .sidebar", count: 0
    assert_select ".overview [data-controller~=menu]", count: 0
    assert_select "dialog", count: 0
    assert_select ".sidebar a[href=?]", inventory_path
  end

  test "connecting Hackatime stores the token against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash(uid: "77", token: "ht_live")
    get "/auth/hackatime/callback"

    # OAuth callback lands in a new tab, not the one the user was on, so this
    # page shows a message and stops rather than loading a second app copy.
    assert_response :success
    assert_select "h3", text: "Hackatime connected"
    assert_select ".sidebar a", count: 0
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
