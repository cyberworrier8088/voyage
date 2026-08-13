## Getting it running

```bash
bundle install
cp .env.example .env      # then fill it in (see below)
bin/rails db:prepare
bin/rails db:seed         # optional demo data
bin/dev                   # http://localhost:3000
```

### Filling in `.env`

| Variable | Where it comes from |
|---|---|
| `HACKCLUB_CLIENT_ID` / `_SECRET` | <https://auth.hackclub.com/developer_apps>, redirect URI `{APP_URL}/auth/hack_club/callback` |
| `HACKATIME_CLIENT_ID` / `_SECRET` | <https://hackatime.hackclub.com/oauth/applications>. Mark it **confidential**; redirect URI `{APP_URL}/auth/hackatime/callback` |
| `HACKCLUB_AUTH_URL` | Defaults to the staging instance outside production. Set to `https://auth.hackclub.com` for the real thing. |
| `BOOTSTRAP_ADMIN_EMAILS` | Comma-separated. These become super admins on first sign-in — *if* the provider sends an email claim, which for this app it may not. |
| `BOOTSTRAP_ADMIN_HCA_IDS` | Same, matched on the `sub` claim (`ident!abc123`), which always arrives. Prefer this. |

`.env` is gitignored. Active Record encryption keys live in Rails encrypted
credentials. Keep `config/master.key` safe and out of the repo.

### Roles

Four of them, on `User#role`, each a superset of the one before it:

| Role | Can |
|---|---|
| `participant` | ship their own submissions. The default. |
| `reviewer` | that, plus the review panel at `/review`. Nothing in `/admin`. |
| `admin` | that, plus the whole Court: users, settings, editing any submission. |
| `super_admin` | that, plus handing out roles. |

`User#admin?` covers admin *and* super admin, and `User#can_review?` covers
reviewer and up, so every gate in the app is asked as a capability rather than
as an equality check on the column. The enum is declared with `prefix: :role`
for exactly that reason: an unprefixed enum would have generated an
exact-match `admin?` and silently locked super admins out of everything.

### Making yourself the first super admin

There is a chicken-and-egg problem: handing out roles requires a super admin.

Sign in once as yourself, then:

```bash
bin/rails runner 'puts User.pluck(:hca_id, :name, :email)'
```

Put your `hca_id` (it looks like `ident!abc123`) in `BOOTSTRAP_ADMIN_HCA_IDS`,
restart, and sign in again — the promotion happens on account *creation*, so it
needs a second pass. Or skip the round trip entirely:

```bash
bin/rails runner 'User.find_by(name: "You").update!(role: :super_admin)'
```

`BOOTSTRAP_ADMIN_EMAILS` works the same way and is the nicer thing to write, but
it only fires if Hack Club Auth sends an email claim, and this app has no way to
ask for one (RESEARCH.md §2). Use the `hca_id` list on a fresh install.

After that, super admins promote each other from the panel. The last remaining
super admin cannot be demoted, by themselves or by anyone else.

---

## How it fits together

```
User ──< Project ──< HackatimeLink
             │          (a named Hackatime project + cached seconds)
             └──< ProjectEvent
                    (the paper trail: ships, comments, verdicts, edits)
Setting  (singleton: submission lock, program-wide start date, patch notes)
```

- **Identity** is the OIDC `sub` claim from Hack Club Auth, not email, because
  email can change. We request `openid email verification_status` and nothing
  else. Send one scope the app is not registered for and Doorkeeper refuses the
  **whole** authorization request, so nobody signs in; `profile` and `slack_id`
  are refused as of 12 Aug 2026, whatever the docs and the discovery document
  say, and `name` is registered but has no OIDC claim bound to it, so asking
  buys a line on the consent screen and nothing else.
  **Do not add a scope to make a missing field appear** — read RESEARCH.md §2,
  which has the one-liner that measures what the app is actually allowed. Claims
  that do not arrive leave their columns null and nothing breaks.
- **Hackatime** is a separate, optional OAuth handshake layered on an existing
  session. It never creates or identifies a user.
- **Every button that starts a handshake** goes through
  `ApplicationHelper#provider_button_options`, which supplies `method: :post`
  (OmniAuth is configured POST-only, so a third-party page cannot kick a user
  through a login round-trip) and `data-turbo="false"`. The second one is
  load-bearing: the request phase answers with a 302 to the provider's origin,
  and Turbo submits forms over `fetch`, which cannot hand a cross-origin
  redirect back to the page, so with Turbo on, the sign-in button silently
  does nothing at all. An integration test asserts the attribute on all of
  them, because the failure is invisible.
- **Counted time** is cached on `HackatimeLink`, refreshed by
  `Hackatime::Refresher`, and never fetched during a page render, so a slow
  Hackatime cannot take a page down.

### The way in

Three gated steps between a first sign-in and the rest of the app, held by
`require_onboarding!` in `ApplicationController` and a single integer column on
the user. There is no wizard object and no state machine gem.

It is **played**, not filled in, and none of it is written in Ruby. Each step is
a visual-novel scene:
`Ui::SceneComponent` draws a backdrop over the whole window, stands Aldren —
whose letter is the premise of the whole app, on the front gate — in front of
it, and puts one line of his dialogue at a time in a text box pinned across the
bottom. You click the box to advance; when he has asked his question, a panel
opens over the scene with the form in it. A beat can name a backdrop, and the
stage moves rooms as the scene reaches it, which is how the last step walks from
the workbench to the tally of hours to the hall without three pages.

Where a scene has answers to pick from, the question hands the floor over: the
options stack vertically, arrow keys move between them (a roving tabindex, so
the menu is one tab stop rather than four), and picking one writes your line
into the box and his reply behind it. The character step is the one that has
them — the three real answers each set the calling they imply, which you can
still change in the panel afterwards, and the fourth is a joke he has an answer
for.

#### The script is a file

`Ui::SceneComponent` is a stage and nothing else: it knows about backdrops,
sides, text boxes and panels, and not one word of what anybody says. The words
are `config/scenes/onboarding.yml`, loaded by `Dialogue`:

```yaml
cast:
  aldren: { name: Aldren, Lord of the Marchlands, portrait: /portraits/aldren.svg, side: npc }
  you:    { name: You, portrait: /portraits/unknown.svg, side: you }
backgrounds: { hall: /backgrounds/hall.svg }
scenes:
  character:
    background: hall
    lines:
      - { speaker: aldren, text: You came. }
    choices:
      - { say: An adventurer., field: user_calling, value: Wayfinder, reply: That will do. }
```

`Dialogue.scenario("onboarding")` reads it; `stage.play script.scene("character")`
pours it onto the stage. `{{ placeholders }}` are filled in from bindings the
view passes and escaped on the way, while the file's own markup renders as
written — it is source, not user input. `starring(you: {...})` recasts a copy
for the person reading, which is how a script written once gets played by
whoever turned up.

A **new scenario is a new file** in `config/scenes` and no Ruby at all: the
scene component, the Stimulus controller and the CSS are already general. What
stays in Ruby is deciding — which recap applies, which of the three appraisals
he gives — because those have rules behind them; the sentences themselves live
in the file under `beats` and `fragments`. `Dialogue.paths` is an array, so the
test suite adds `test/fixtures/scenes` and plays a scenario the app has never
heard of.

Whichever of the two is talking is lit and the other dims back into the room.
Before the character step is done there is no name and no face, so the nameplate
says "You" over an empty portrait and gains both the moment you choose them —
which is exactly what he is asking about. Each answered step comes back as an
opening beat of the next one, in whichever voice owns it
(`OnboardingHelper#answer_line`): who you are is yours to say, and what he made
of it is his. He appraises the point-buy by its shape and never by its numbers —
`Onboarding.ability_shape` returns the one or two abilities out in front, or
`:generalist` when nothing really leads — because a list of four numbers you
just typed in is a receipt, not a reply.

`scene_controller.js` is an enhancement, not the page. The server renders every
line at once, each labelled with who said it, and the panel open underneath;
`connect()` adds `scene--js`, which is what folds that down to one line and a
click. With the controller dead the whole scene is a single read, and the form
still works. Coming back to a step you have already answered — a failed submit,
a roll of the dice, a back button — opens the panel straight away rather than
replaying four lines you have read.

1. **Who you are.** Name, kin, calling, portrait.
2. **What you are good at.** `Onboarding::ABILITY_POOL` points spent across four
   abilities with `−`/`+` keys, a live counter, and a submit button that stays
   shut until the pool is empty (`points_controller.js`). The counter is a
   courtesy; `User#abilities_spend_the_whole_pool` is the rule, because the
   browser can be told anything.
3. **The quest.** Aldren explains what a project is, why the hours have to be
   visible, and what it pays, walking the scene through three backdrops as he
   goes, and then asks for it — "the work" (`projects/_work_fields`, the same
   partial the submission form renders in its own panel), answered in the
   scene's panel rather than on another page. It saves a real draft in the
   `:the_work` validation context, which is the one place a project may exist
   without a screenshot; he reads it back by name, and the closing click ends
   the way in on the project's own page.

"⚄ Roll the bones" fills a step in server-side, through the same `Onboarding`
methods the form validates against, so the dice cannot invent a character the
form would refuse. A property test rolls twenty of each and asserts they all
pass. The last step has nothing to roll and says so.

All the art is placeholder and admits it: flat SVGs in `public/portraits/` and
`public/backgrounds/`, labelled as placeholders in the drawing itself. The two
that stand in the scene — the unknown portrait and Aldren's — are drawn in the
same hand, a square bust in a thin frame, so an unreplaced one is obvious.
Replacing one is replacing a file, and the scene file is where the paths are
written.

### The counting window

Only Hackatime time logged on or after a start date counts. That date is
**admin-controlled**:

1. `Setting#default_hackatime_start_on`: the program-wide default.
2. `User#hackatime_start_on`: a per-user override, editable on the user's
   admin page. Blank falls back to the default.

Participants cannot set it. `User#counting_start_on` resolves the two.

> The one unverified contract in this app is whether Hackatime's projects
> endpoint honours `start_date`. `Hackatime::Client#windowed` cross-checks the
> per-project sum against the `/hours` endpoint (which definitely does) and
> flags a mismatch instead of hiding it. Read RESEARCH.md §3 before treating
> these numbers as a payout figure.

### The submission lock

`Setting#submissions_locked` blocks participants from creating, editing or
withdrawing submissions. It is enforced in `Project#submissions_must_be_unlocked`
(**a model validation, not a controller check**), so console work and any
future API endpoint are covered too. Admins bypass it explicitly via
`bypass_submission_lock`, which is single-use and clears after the save it was
set for.

### Review, and the paper trail

A submission moves `draft → submitted → (rejected → submitted)* → approved`.
`Project#ship!` is the only way in, and it serves both the first hand-in and
every one after a rejection, so a rejection is not a terminal state: it is the
work back in its owner's hands with the reason attached.

Everything that happens to a submission is a row in `project_events`, and the
trail is the feature, not a log:

| `kind` | Written by | Visible to |
|---|---|---|
| `shipped` / `reshipped` | the participant, via `ship!` | everyone |
| `commented` | a reviewer, either way | depends on `visibility` |
| `rejected` / `approved` | a reviewer, via `decide!` | everyone |
| `justified` | a reviewer, alongside an approval | reviewers and admins |
| `edited` | anyone whose save changed a trailed field | reviewers and admins |

Four things are worth knowing about it:

- **Append-only.** `ProjectEvent#readonly?` is `persisted?`, and the table has
  no `updated_at`. Nothing rewrites history, so nothing has to be trusted not
  to. This is why there is no `paper_trail` gem here: one typed, ordered,
  per-row-visible table is both the audit log and the thing the UI renders,
  and adding a second history mechanism would mean two.
- **Visibility is chosen by picking a collection, never by hiding a row.**
  `Project#shared_events` is what the participant's page renders and
  `Project#events` is what the reviewers' page renders; `TimelineComponent`
  has no idea who is reading. An approval therefore writes **two** rows — the
  public verdict and the internal justification — rather than one row with two
  bodies, so no renderer ever has to decide which half of a row is safe.
- **An edit is attributed or it is not recorded.** `record_edit` reads
  `Current.actor` (set per-request in `ApplicationController`) and writes
  nothing when it is blank. A seed run or a console fix leaves no entry,
  because an entry attributed to nobody reads as the participant's doing. It
  diffs a whitelist (`Project::TRAILED_FIELDS`) plus the screenshot, which is
  an attachment and so never appears in `saved_changes`.
- **Two reviewers cannot both decide.** `Project#decide!` takes a row lock and
  re-checks `decidable?` *inside* the transaction, so the loser's verdict is
  refused rather than stacked on top; `ReviewDecision` turns that into
  "This submission has already been decided." on the form they used.

What a verdict must *say* lives in `ReviewDecision`, an ActiveModel form
object, not in the controller: a rejection requires a reason, an approval
requires both a note to the participant and an internal justification, and
nobody reviews their own work. Those rules have to come back attached to the
field that is missing with the half-written text still in the box, which is
what a form object is for. `approve!`/`reject!` are the mechanism and assume
they have been given what they need.

Reviewing is deliberately exempt from the submission lock — `decide!` sets
`bypass_submission_lock`, `ship!` does not — because reviewing is exactly what
happens after a round closes.

### Patch notes

`Setting#patch_notes` is free text an admin publishes from the dashboard. The
notice key in the corner of every page shows it, with a dot until the reader
opens it, which is why `patch_notes_published_at` is stamped on a `before_save`
guarded by `patch_notes_changed?`. Stamping it on every save would relight the
dot for everyone each time an admin touched an unrelated setting. The browser
remembers what it has read in `localStorage`; nothing is stored server-side.

---

## The front gate

The home page is a game's main menu, not a landing page: one screen, the
wordmark, one control.

One address, two screens. Signed out you get the gate. Signed in you get [the
overview](#the-overview) instead — a main menu that skips itself once you have
a save file is not a main menu, but neither is one you are walked through every
time you come back to a game you are already playing.

The block sits hard against the left edge (`place-items: center start`) rather
than in the middle. It is the only thing on the screen, so it does not need the
centre to be read, and putting it where the eye starts leaves the painting the
rest of the frame.

The wordmark is `public/logo.png`, the Voyage mark: artwork rather than set
type, so it is an `<img>` inside the `<h1>` and the page's accessible heading is
that image's alt text. Nothing on the page darkens the art behind it, because
the mark's own dark brush strokes are what seat it on the painting. Its shadow
is a `drop-shadow`: the PNG is transparent outside the strokes, and `box-shadow`
would trace the rectangle instead of the mark.

### The one control

Signed out, it is an email field and a button. Signed in, it is a plain door
onto the submissions, because there is nothing left to ask and the form would
exist to be ignored.

**The email is never stored.** Its whole job is to reach the provider: the field
is named `login_hint`, `omniauth_openid_connect` reads that straight off the
request params in its request phase and puts it on the authorize URL, and Hack
Club Auth opens with the address already filled in. Rename the field and nothing
breaks loudly; the handshake still works, it just asks for the email a second
time. An integration test pins the name for that reason.

The form goes through `ApplicationHelper#provider_form_options`, the `form_with`
sibling of `provider_button_options`, so the POST-only and `data-turbo="false"`
reasoning lives in one place for every handshake in the app.

### The fire

`hearth_controller.js`: a Doom-style fire simulated as heat in a typed array,
rendered as ASCII, and coloured by a gradient clipped to the glyphs so it costs
one `textContent` write per frame. Mousing across it shoves heat at the cursor
and throws sparks; clicking pops a burst wherever it lands, including up in the
empty sky where hovering deliberately does nothing.

`reach` is how far up the frame the flame climbs, and three things are placed
against it: `.hearth__flames`'s gradient stops, `.hearth__dim`'s ramp, and the
scrim. Move `reach` and all of them want moving, or the top of the fire renders
as dark maroon noise over a band of darkness with nothing in it.

It is decoration on the main thread, so cost is a real constraint. Everything in
the loop is O(cells) per frame and cells go as the *area* of the viewport, which
means a hero that is fine on a laptop is four times the work on a large monitor
and then lands on someone's phone. Five things hold that down, roughly in order
of how much they matter:

1. **It does not run when it cannot be seen.** An `IntersectionObserver` stops
   the loop once the visitor has scrolled to the map, and the Page Visibility
   API stops it in a background tab. Nothing else here saves as much: the
   alternative is all of the work for none of the benefit.
2. **The grid is capped at a cell budget**, not left to follow the viewport.
   Over budget, the glyphs are scaled up until it fits, which costs a little
   fineness in the tongues and is a far better trade than a fine fire at six
   frames a second. The budget halves on a device reporting few cores or little
   memory.
3. **One 32-bit xorshift word per cell**, sliced into three decisions from
   disjoint bit fields (decay, drift, gust). Three `Math.random()` calls per
   cell was the most expensive thing in the file.
4. **Preallocated `Uint16Array` frame buffers**, decoded in chunks, rather than
   strings built a character at a time. Same pixels, a fraction of the garbage,
   which on a small device is the difference between a lower frame rate and
   periodic hitching.
5. **A governor** that watches how long a frame actually takes and steps the
   frame rate down if the device cannot keep up. It only ever steps down; a fire
   that speeds up and slows down again reads worse than one that is just slow.

### The layers under it

`.hearth__scrim` is the dark bed the fire lies on, and the reason ASCII reads
against a painting at all. It is an *underlay* in both senses: it paints below
the flames (it comes first in the document, and every layer in the section
shares `z-index: 0`, so document order is the stack), and it is shaped to the
fire (anchored to the bottom edge, spent a little above the tallest tongues)
rather than to the middle of the screen. An earlier version was a dark ellipse
centred at 45%, which sat behind the wordmark instead: it dimmed the one part of
the painting worth looking at and did nothing for the fire.

The fire burns against `public/hero.jpg`, the Voyage key art, rather than flat
black. `.hearth__dim` sits between them, and it is a **ramp, not a wash**: fully
transparent across the sky, coming on only around the height the flames reach,
and near-opaque by the base. A flat 60% wash over the whole section was the
first attempt and it is a blunt instrument; the fire only needs darkness where
the fire is, and holding the entire painting down to buy that throws away the
top two-thirds of the artwork for nothing.

Its stops are in `vh`, not percentages, for the same reason the glow's are: the
section is `116dvh`, so a percentage is measured against a bottom edge 16vh
below the fold and most of the ramp lands on screen nobody is looking at.

Two things to know before swapping the art:

- It is displayed with plain `object-fit: cover`, so the whole frame is in play,
  including the artwork's own "hack club Voyage" wordmark and NYX cartouche,
  which sit across the middle behind the logo. To crop past them instead, scale
  `.hearth__scene img` up with `transform-origin: 50% 100%` so the zoom stays
  anchored to the bottom edge.
- It lives in `public/`, so it is served as `/hero.jpg` with **no digest**, so a
  replacement of the same name will be cached by browsers that already have it.
  Moving it into `app/assets/images` would buy fingerprinting.

Keep scrolling and the fire burns down onto a map of the marchlands, with a
letter from the local lord dropped on it at an angle. There is deliberately no
"scroll down" button, and the map does not fade in: the hearth is a viewport and
a bit tall (`116dvh`, padded back by the overhang so the wordmark still centres
in the first screen), the map section is pulled up by that same overhang so its
top edge lands exactly on the fold, and `z-index` puts the flames over it. So
the front gate is dark to the bottom of screen one and the fire carries on down
over the top of the map, thinned out across the whole overhang. Otherwise the
flame's base, which is its densest row, would stop dead in a straight line.

That fade band is `--hearth-fade`, declared once on `.hearth` and inherited by
every opaque layer inside it: the flames, the hero art and the dimmer all have
to stop being opaque over exactly the same distance or the seam reappears as a
hard edge in one of them. The scrim especially: it is at its darkest along its
bottom edge, which is over the map. The glow is the one exception. It hangs
below the section, so its own box is the wrong ruler and it measures the same
two lines in absolute `vh` instead. Left unmasked, `overflow: hidden` clipped it
mid-strength and drew a warm band across the top of the map.

Two earlier versions are worth not repeating: fading the whole map in over the
seam read as a washed-out band across the top of it, and sliding the map up
*above* the fold instead put its bright vellum directly behind the near-white
base of the flame, which read as a solid block.

The map itself is a placeholder off placehold.co, named once in
`Keep::MAP_PLACEHOLDER_URL`. It is remote on purpose, because nothing committed here
pretends to be the map, so dropping in the real art is one line. Whatever
replaces it gets cropped with `object-fit: cover` to whatever shape the
viewport is, so keep the interesting parts away from the edges.

---

## The overview

What you land on once you are signed in: the map full-bleed, a greeting in the
corner, and a rail of keys down the right-hand side for inventory, skills and
leaderboard. The gate is a landing page with nowhere to go but its own button,
so it has no signpost; the overview is inside the app and keeps it.

All three are real routes — `/inventory`, `/skills`, `/leaderboard` — and all
three are placeholders for now, each one an honest empty state rather than a
key that does nothing when pressed. The leaderboard is deliberately not wired
to real counts: the moment it ranks people it needs an answer for what it ranks
on and who is allowed to appear on it, and neither is settled.

The rail opens them in a dialog over the map without leaving the map, and the
arrangement that makes that safe is worth stating once:

- `Ui::HudComponent` wraps each page's body in a Turbo frame. The rail points
  at that frame, so **the modal loads the actual route** rather than a copy of
  it kept in step by hand.
- The **⤢ Fullscreen** control in the dialog is a plain link to the very
  address on display, targeting `_top`. Expanding a panel *becomes* that page.
- The frame id is `Ui::HudComponent::FRAME`, shared with the dialog markup and
  `hud_controller.js`. Get it wrong and nothing errors — the click just
  navigates the whole page and the modal never opens — so a test asserts the
  two match.
- The keys are **plain links in the markup**. `hud_controller.js` aims them at
  the frame on connect, so a browser that never runs it navigates to three real
  pages instead of loading them into a dialog nothing can open.
- It is a real `<dialog>` opened with `showModal()`, which is where the focus
  trap, the inert background and Esc come from. Closing hands focus back to the
  key that opened it, and resets the frame so the next key does not open onto
  the last one's panel.

The map is the same picture and the same CSS as the one under the front gate —
`.overview__map` shares `.marchlands__map`'s rule outright. What differs is the
scrim: it has to make the greeting readable, and the corner wash that does that
on a wide screen is a small ellipse in a tall narrow box, so below the
signpost's breakpoint it becomes a band across the top instead.

---

## The corner

Two things are pinned to the top-right of **every** page, rendered from the
layout rather than from any view, and both at body level so no page's stacking
or overflow can trap them:

- **`Ui::TitleBarComponent`**: the glyph keys: patch notes, a ? holding the
  three steps, and settings. They started on the home page and now follow the
  visitor in, so whatever they learned to reach for on the way through the door
  is still in the same corner afterwards. `menu_controller.js` owns the whole
  bar rather than one controller per key, because the panels are mutually
  exclusive: opening one has to close the others, and that is only cheap if a
  single object knows about all of them.
- **`Ui::FlashComponent`**: notifications, stacked under the keys, each with a
  dismiss ✕ (`toast_controller.js`). They were inline banners inside `<main>`,
  which meant every flash shoved the page down around whatever was being read.
  Nothing auto-dismisses: half of these carry a failure someone needs to
  actually read. Dismissal removes the element outright rather than animating
  out, because `animationend` never fires under `prefers-reduced-motion` and a
  ✕ that sometimes does nothing is worse than a missing fade.

The settings panel grows one extra control in development: **Reset the
database**, which clears every table, purges the uploads and re-runs
`db/seeds.rb`, then signs you out — the account you were using does not survive
it. The work is `DevReset`, the route is drawn inside a `Rails.env.development?`
guard in `config/routes.rb`, so outside development it does not exist rather than
merely being refused. It deletes rows and leaves the schema alone, because it
runs inside a live request: dropping the database file out from under the
connection pool would take the server with it. For a schema change, still
`bin/rails db:reset`.

A toast paints an opaque `night-800` base and takes its tone colour from a
`--toast-tint` custom property rather than a `bg-*` utility. That is not
fussiness: utilities outrank `@layer components`, so a `bg-*` tone would
*replace* the opaque base instead of tinting it, and the map and the fire would
show straight through the notification.
---

## The design system

Everything visual lives in two places:

- **`app/assets/tailwind/application.css`**: the whole palette, type stack,
  shadows and radii as `@theme` tokens, plus the gamified chrome the whole kit
  is built from: `plate` (a chamfered panel, with `rivets`, `plate-sunken`,
  `plate-warning`, `plate-success` and `plate-strip`), `banner` /
  `banner-quiet` (nameplates), `btn-key` (a button you can press), `chip`,
  `rule-fade` and `text-gilded`. No view hardcodes a hex value.

  The chamfer is a `clip-path`, which cuts through a normal CSS `border` and
  leaves the diagonals bare, so a plate paints its edge as its own background
  and lays the fill on a pseudo-element inset by the edge width. Same reason
  depth comes from `filter: drop-shadow` rather than `box-shadow`: a shadow
  would be clipped away with the corners.
- **`app/components/ui/`**: the component set: `ButtonComponent`,
  `PanelComponent`, `FieldComponent`, `BadgeComponent`, `FlashComponent`,
  `EmptyStateComponent`, `PageHeaderComponent`, `StatComponent`,
  `NavComponent`, `DefinitionListComponent`, `TitleBarComponent`.

On top of that sits the motion layer — four duration tokens and one easing
curve, `key-lift` / `key-flat` (a card, row or sign you can press, answering
the keyboard as well as the pointer), `reveal` / `reveal-set` (a screen dealing
itself in) and `tally` (a number that counts up to itself). What each of those
borrows from a game, where it landed and what it is not allowed to cost is
written up in [`docs/game-feel.md`](docs/game-feel.md).

A redesign is an edit to the token block and, at most, the component classes.
Views compose components; they do not style.

Two domain components, `ProjectCardComponent` and `HackatimePickerComponent`,
sit alongside them so the participant and admin views render submissions
identically.

Program naming (the wordmark, tagline and the three steps behind the ? key) is
in `config/initializers/branding.rb`.

### Fonts

Titles use **GreenGoth**, a blackletter display face
([Fontesk](https://fontesk.com/greengoth-font/), by Dimitri Antonov, listed
free for commercial use, which permits self-hosting). **The font file is not
committed**; see [`app/assets/fonts/README.md`](app/assets/fonts/README.md)
for the one-step install. Without it the app renders fine on a serif fallback
stack; only the gothic flavour is missing.

Body copy is **Domine**, a serif, because blackletter at paragraph sizes is
unreadable. **Caveat** (`font-hand`) is the one hand, and it is scoped to text
that is meant to read as written by someone in the world rather than by the
site. Today that is the lord's letter on the map and nothing else. There is no
sans-serif anywhere in the design: `--font-sans` and
`--default-font-family` are both redefined to the serif stack so that neither a
stray `font-sans` utility nor Tailwind's preflight can reintroduce one.

---

## Tests

```bash
bin/rails test          # models, services, integration
bin/rails test:system   # real browser walkthrough, writes tmp/screenshots/
bin/rails zeitwerk:check
bundle exec rubocop
bundle exec brakeman
```

No test touches the network: WebMock blocks it and OmniAuth runs in test mode.

The suite deliberately covers the things that would be expensive to get wrong:
admin authorization on **every** admin route and reviewer authorization on
every review route (both enumerated, so a new route that forgets its
`BaseController` fails), that an internal note or justification never reaches
the participant's page, that neither verdict can be recorded without what it
must say, that the second of two simultaneous reviewers is refused, screenshot
content-type rejection, the submission lock on create *and* update, the
start-date window reaching the Hackatime request, and sign-in creating then
re-finding the same user.

`test/system/walkthrough_test.rb` renders every page in headless Firefox and
saves screenshots: proof the app paints, not just that the ERB parsed.
