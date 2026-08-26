# frozen_string_literal: true

require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  # Pinned, because getting it wrong takes sign-in down for everybody instead of
  # degrading anything: Doorkeeper refuses the whole authorization request with
  # `invalid_scope`. The list was established by probing the token endpoint with
  # the real client id, against a deliberately bogus scope as the control (see
  # RESEARCH.md §2). A unit test cannot re-run that probe (the suite has no
  # network) so this guards the list against being "corrected" back to
  # something that reads better and does not work.
  # The default, and not `HACK_CLUB_OIDC_SCOPES`: a deployment overrides that one
  # from HACKCLUB_SCOPES, so asserting on it would be asserting on whatever is in
  # somebody's `.env` today. What has to hold is that the list this ships with
  # works on a registration nobody has touched.
  test "we ask Hack Club Auth only for scopes this client is registered for" do
    assert_equal %w[openid email verification_status], HACK_CLUB_OIDC_DEFAULT_SCOPES

    # Both are on the provider's community tier and so are a tick-box away on
    # the developer app, but *this* client is not registered for them yet, and
    # each one takes the whole authorization request down with it until it is.
    # Registration first, then this list.
    [ "profile", "slack_id" ].each do |unregistered|
      assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, unregistered,
                          "#{unregistered} is not registered for this client and takes sign-in down with it"
    end

    # Registered, and still not asked for: no OIDC claim binds to `scope: :name`,
    # so it only adds "See your name" to the consent screen and returns nothing.
    assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "name"

    # Accepted, and still not in the default. `birthdate` and `address` are read
    # now (the Airtable export reports Birthday and Country), but a deployment
    # asks for them through HACKCLUB_SCOPES on a registration that grants them.
    # Putting them here would ask on every installation, including the ones where
    # that takes sign-in down. `phone` nothing reads at all.
    [ "phone", "birthdate", "address" ].each do |absent|
      assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, absent
    end
  end

  # HACKCLUB_SCOPES adds to the default and cannot subtract from it, so this
  # holds whatever is in somebody's `.env`. It is asserted because losing
  # `email` this way is silent: sign-in still succeeds, and the account it
  # writes has a null email, so it is not an admin however
  # BOOTSTRAP_ADMIN_EMAILS is set, has no Email in the Airtable export, and
  # cannot be looked up in Slack.
  test "the configured scopes always carry the default ones" do
    assert_equal [], HACK_CLUB_OIDC_DEFAULT_SCOPES.map(&:to_sym) - HACK_CLUB_OIDC_SCOPES
  end

  test "a scope is asked for once however often it is listed" do
    assert_equal HACK_CLUB_OIDC_SCOPES.uniq, HACK_CLUB_OIDC_SCOPES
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
  test "no scope we ship with actually carries a name claim" do
    assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "profile",
                        "profile is the only scope that carries `name`; if it has been " \
                        "registered, set HACKCLUB_SCOPES and update this test"

    assert_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "email",
                    "email is registered and carries the only email claim, and " \
                    "BOOTSTRAP_ADMIN_EMAILS has nothing to match without it"
  end

  # Until a name claim arrives, the character a participant builds on onboarding
  # is the only name we have for them, so it has to win.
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
    # One hero control, which now opens the conversation rather than a sign-in.
    # The only other thing on the page is the quiet way back for somebody who
    # has already been here, and a second sign-in landing here is a design
    # regression rather than an extra link.
    assert_select "a[href=?]", onboarding_path(step: Onboarding::FIRST_STEP), count: 1
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 1
  end

  # The email is not stored anywhere. Its whole job is to reach the provider as
  # `login_hint`, which omniauth_openid_connect reads straight off the request
  # params and puts on the authorize URL, so Hack Club Auth opens with the
  # address already filled in. Rename the field and that silently stops
  # happening: the handshake still works, it just asks for the email twice.
  #
  # It is asked for at the end of onboarding rather than on the first screen, on
  # the screen that follows taking the quest: the conversation with Aldren runs
  # signed out, and an account is what a promise to somebody needs.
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

  # And the first screen opens on the conversation, with a way past it for
  # somebody who has already had it.
  test "the gate leads into onboarding, and offers sign-in to anybody who has been here" do
    get root_path

    assert_select "a[href=?]", onboarding_path(step: Onboarding::FIRST_STEP)
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false"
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
    get profile_settings_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hackatime"), "false"
  end

  # The sidebar links are furniture a visitor meets on onboarding, so they have to still
  # be in the same corner once that visitor is signed in. These three carry no
  # caption (that is the trade for standing in a row rather than a column) so
  # the name is an `aria-label`, and it is the only name they have.
  test "the glyph links follow the visitor onto every signed-in page" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".menu-bar button[aria-label=?]", "How it works"
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".menu-bar div[role=dialog][aria-label=?]", "Settings"
  end

  # Every flourish in the app can be switched off from one panel, and each one
  # arrives in the state the browser will actually be in. The checkbox is what
  # a visitor sees before any JavaScript runs, so the markup is the default. A
  # panel that rendered them wrong and relied on the controller to correct them
  # would show a lie for a frame, and would show it forever to somebody whose
  # scripts never ran.
  test "each flourish has a switch, drawn in the state it will be in" do
    sign_in_as(create_user)
    get projects_path

    Ui::SidebarComponent::SWITCHES.each do |key, label, _, default_on|
      # `message:` and not a trailing string: assert_select reads a bare String
      # after the substitutions as the text the element must have, so a helpful
      # failure message becomes a second assertion that always fails.
      assert_select "input[type=checkbox][name=?][data-menu-setting-param=?]",
                    key, key, message: "no switch for #{label.inspect}"

      # Substitutions first, then the options hash: assert_select reads its
      # arguments positionally and a hash in the middle is taken for a
      # substitution value.
      assert_select "input[type=checkbox][name=?][checked=checked]", key,
                    count: default_on ? 1 : 0,
                    message: "#{label.inspect} should start #{default_on ? "on" : "off"}"
    end
  end

  # Sound is the only switch that starts off, and the reason is not taste: a
  # page that makes a noise nobody asked for arrives in a shared space with other
  # people in it and cannot be taken back. Asserted by name rather than left to
  # the loop above, so removing the default from SWITCHES fails here loudly
  # instead of quietly making the app audible.
  test "sound starts off, and it is the only one that does" do
    off = Ui::SidebarComponent::SWITCHES.reject { |_, _, _, default_on| default_on }

    assert_equal [ "sound" ], off.map(&:first)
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

  # The reset button wipes the database. It belongs to a developer looking at a
  # local copy and nobody else, so its absence everywhere else is the thing
  # worth pinning: the route is not drawn outside development, and a settings
  # panel that offered the button would raise on the missing path helper rather
  # than render a dead one.
  test "the reset button is nowhere to be found outside development" do
    assert_not Rails.application.routes.url_helpers.respond_to?(:dev_reset_path),
               "the reset route is drawn in #{Rails.env}"

    sign_in_as(create_user)
    get projects_path

    assert_select "div[role=dialog][aria-label=?]", "Settings" do
      # Signing out lives in the account corner, so outside development the
      # panel carries no form at all.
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
    # behind the ? button; nothing on the page restates them.
    assert_select "section.hearth h1 img.hearth__wordmark"
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".menu-bar button[aria-label=?]", "How it works"
    assert_select "div[role=dialog][aria-label=?]", "How it works"
  end

  # The dimmer is not decoration: the artwork is pale pink and the flame's own
  # gradient runs to near-white at its base, so without it the two cancel out
  # and there is no visible fire at all.
  test "the front gate is painted on the hero art behind a dimmer" do
    get root_path

    # The largest thing on the largest page, so its delivery is asserted rather
    # than assumed: a `srcset` so a phone does not fetch the desktop crop, and
    # an intrinsic size so the fire is not drawn over a box that then resizes.
    assert_select "section.hearth .hearth__scene img[src=?][srcset][width][height]",
                  Keep.hero_url
    assert_select "section.hearth .hearth__dim"
  end

  # Every image on the front gate is served from this origin and in a format the
  # browser gate already guarantees. `allow_browser versions: :modern` is
  # defined by Rails as the browsers that support WebP, so a WebP with no
  # fallback is not a bet. Anything that could not decode one was turned away
  # with a 406 before this page rendered.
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

  # The stylesheet used to open with an `@import` at fonts.googleapis.com, which
  # broke the project's own "no external asset hosts" rule and put a third-party
  # request in front of a page used by minors. The faces are in
  # app/assets/fonts/ now, and this is what stops the next one creeping back.
  test "no page reaches out to another host for an asset" do
    get root_path

    assert_select "link[href^=?]", "http", count: 0
    assert_select "script[src^=?]", "http", count: 0

    # Both spellings. Tailwind rewrites `@import url("…")` in the source to a
    # bare `@import "…"` in the build, so a check for only the `url()` form
    # passes against a stylesheet that is still reaching out to Google, which
    # is exactly what it did until this line was written the other way round.
    # The license banner is the one external URL allowed, and it is a comment.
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
    # No stamp, so nothing for the browser to compare against: no dot, and the
    # panel does not open itself.
    assert_select ".sidebar-root[data-menu-notes-stamp-value=?]", ""

    Setting.current.update!(patch_notes: "The gates open Friday.")
    get root_path

    assert_select "div[role=dialog][aria-label=?]", "Patch notes", text: /gates open Friday/
    assert_select ".sidebar-root[data-menu-notes-stamp-value=?]",
                  Setting.current.patch_notes_published_at.to_i.to_s
  end

  # The sidebar is not drawn on the gate at all, and the lane the body reserves
  # for it goes with it, because `body:has(.sidebar)` is what reserves it. A gate
  # that runs edge to edge cannot have an empty 5rem strip down one side of it.
  # What stays is the corner: the app can still explain itself to somebody who
  # has not signed in.
  test "the front gate has no sidebar, and the corner regardless" do
    get root_path

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button", count: 3
  end

  # Signed out there is nowhere to go anyway. Signed in there is, and the gate
  # still does not offer it: a main menu has one control on it, and the whole
  # home page hanging down the side of the pitch is not that. `sidebar_links?`,
  # the same lever the onboarding flow pulls.
  test "the front gate has no sidebar signed in either" do
    sign_in_as(create_user)
    get root_path

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button", count: 3
    # The account is not a destination, so it is not what went away, and the
    # way out rides along with it.
    assert_select ".account__pill"
    assert_select ".account form[action=?]", sign_out_path
  end

  # And once there is somewhere to go, the sidebar carries it. No drawer, no
  # breakpoint, no second rendering behind a ☰: it is `fixed` and the body
  # reserves its lane, so what a phone gets is what a desk gets with smaller
  # captions. That is the whole reason the signpost is gone.
  test "every signed-in page carries the destinations in the same sidebar" do
    # A veteran, because two of the four links are locked until an act opens
    # them and a locked link is a span rather than a link. What this asserts is
    # the shape of an opened sidebar; the locked shape has its own test.
    sign_in_as(create_veteran)
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main" do
      assert_select "a .sidebar__name", text: "Projects"
      assert_select "a .sidebar__name", text: "Inventory"
    end
    # The way back to the home page at the head of the sidebar, and signing out
    # beside the name in the bottom corner.
    assert_select ".sidebar a[href=?]", overview_path
    assert_select ".account form[action=?] input[name=_method][value=?]", sign_out_path, "delete"
  end

  # Three of the destinations have a painted item instead of a glyph. Asserted
  # as "art where there is art, glyph where there is not" rather than as three
  # img tags, because the half that would break silently is the fallback: a link
  # with neither is a link with a caption and a hole above it.
  test "the sidebar draws art for the destinations that have it and glyphs for the rest" do
    sign_in_as(create_veteran)
    get projects_path

    assert_select ".sidebar__link img.sidebar__art[src=?]", "/submissions.webp"
    assert_select ".sidebar__link img.sidebar__art[src=?]", "/inventory.webp"
    assert_select ".sidebar__link img.sidebar__art[src=?]", "/leaderboard.webp"

    # Decorative: the caption beside it is already the link's accessible name,
    # so art that announced itself would read every destination out twice.
    assert_select "img.sidebar__art[alt=?]", ""

    # And the wordmark, which has no art drawn for it, is not left blank.
    assert_select ".sidebar__home" do
      assert_select ".sidebar__glyph", text: "⚜"
    end
  end

  # The item is the link, not a picture sitting on one: an art link carries no
  # card at all. Worth an assertion of its own because the failure is silent.
  # A stray `card` reads as a slightly heavier link rather than as broken, and
  # it also takes the focus ring with it, since `.card.lift:focus-visible`
  # trades the outline for a lit card edge that an art link does not have.
  test "an art link is the art, with no card under it" do
    sign_in_as(create_veteran)
    get projects_path

    assert_select ".sidebar__link--art", 3
    assert_select ".sidebar__link--art.card", count: 0
    # The glyph links keep their cards: the wordmark, and the shop link,
    # which has no painting yet.
    assert_select ".sidebar__link.card", 2
  end

  # A page you can open because of what your account is does not belong in the
  # same run of links as the ones everybody has. The rule across the column says
  # so to whoever can see it; the second landmark, with its own name, is what
  # says it to whoever cannot. Asserted as two named navs rather than as the
  # presence of a decorative div, because the div is the half that does not
  # matter.
  test "the sidebar keeps the role-locked destinations behind a line of their own" do
    sign_in_as(create_user(role: :admin))
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main" do
      assert_select "a[href=?]", projects_path
      assert_select "a[href=?]", admin_root_path, count: 0
    end
    assert_select ".sidebar nav[aria-label=?]", "Staff" do
      assert_select "a[href=?]", admin_root_path
      # Review is a card on the overview, not a second sidebar link: the sidebar is
      # the same list of places whichever half of the app you are in.
      assert_select "a[href=?]", review_root_path, count: 0
    end
  end

  # Both halves of the app have a "projects" controller, so the participant link
  # would light up next to Admin on a review page if it went by name alone.
  test "the participant link is not lit while the reader is in the review panel" do
    project = create_shipped_project
    sign_in_as(create_reviewer)

    get review_project_path(project)

    assert_select ".sidebar a[href=?][aria-current]", projects_path, count: 0
    assert_select ".sidebar a[href=?][aria-current=?]", admin_root_path, "page"
  end

  # And a participant has nothing on the far side of it, so there is no line
  # and no second landmark. An empty group with a rule over it would be the
  # app pointing at a page it will not name.
  test "a participant's sidebar is one group with no line in it" do
    sign_in_as(create_user)
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main"
    assert_select ".sidebar nav[aria-label=?]", "Staff", count: 0
    assert_select ".sidebar .sidebar__rule", count: 1
  end

  # The onboarding flow opts out of the destinations (they all point at rooms
  # you cannot use until it is finished) so it has no sidebar either. Settings
  # and the way out are not part of the flow and should not be hostage to it,
  # and neither of those was ever in the sidebar.
  test "onboarding drops the sidebar but keeps the corners" do
    sign_in_as(create_user(onboarding_step: 0))
    get onboarding_path(Onboarding::FIRST_STEP)

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".account form[action=?]", sign_out_path
  end

  # A brand new account has nothing to show on a submissions list, so it lands
  # in onboarding rather than on an empty page with no obvious next move.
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

  # The home page, not the submissions list. Coming back to a game puts you on
  # the map; the filing cabinet is somewhere you walk to from there.
  test "signing in an established participant lands on the overview" do
    user = create_user(hca_id: "ident!established")
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id)

    get "/auth/hack_club/callback"

    assert_redirected_to overview_path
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

  # Two screens, two addresses, and the gate stays the gate for everybody. What
  # a session changes is the one control on it: no point asking for an email
  # from somebody who is already in, so the form becomes a link to `/home`.
  test "the gate's one control becomes a link once you are signed in" do
    sign_in_as(create_user)
    get root_path

    assert_response :success
    assert_select "section.hearth"
    assert_select "a[href=?]", overview_path, text: /enter/
    # And no sign-in form put in front of somebody who has already signed in.
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 0
    assert_select "input[name=?]", "login_hint", count: 0
  end

  # The home page used to own a sidebar of its own, down the right-hand edge of
  # the map, holding the three things you are carrying, and a dialog it opened
  # them into. Both are gone: the sidebar is the layout's, on the left with
  # everything else, and the three are pages you navigate to. What is left is
  # the map and the greeting, which is all this page ever actually was.
  test "the home page no longer carries furniture of its own" do
    sign_in_as(create_veteran)
    get overview_path

    assert_select ".overview .sidebar", count: 0
    assert_select ".overview [data-controller~=menu]", count: 0
    assert_select "dialog", count: 0
    # But the links it used to hold are still one press away, from here and
    # from everywhere else.
    assert_select ".sidebar a[href=?]", inventory_path
  end

  test "connecting Hackatime stores the token against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash(uid: "77", token: "ht_live")
    get "/auth/hackatime/callback"

    # The tab this lands in is not the one they were working in, so it says so
    # and stops rather than loading a second copy of the app.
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
