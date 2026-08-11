## Getting it running

```bash
bundle install
cp .env.example .env      # then fill it in — see below
bin/rails db:prepare
bin/rails db:seed         # optional demo data
bin/dev                   # http://localhost:3000
```

### Filling in `.env`

| Variable | Where it comes from |
|---|---|
| `HACKCLUB_CLIENT_ID` / `_SECRET` | <https://auth.hackclub.com/developer_apps> — redirect URI `{APP_URL}/auth/hack_club/callback` |
| `HACKATIME_CLIENT_ID` / `_SECRET` | <https://hackatime.hackclub.com/oauth/applications> — mark it **confidential**, redirect URI `{APP_URL}/auth/hackatime/callback` |
| `HACKCLUB_AUTH_URL` | Defaults to the staging instance outside production. Set to `https://auth.hackclub.com` for the real thing. |
| `BOOTSTRAP_ADMIN_EMAILS` | Comma-separated. These become admins on first sign-in. |

`.env` is gitignored. Active Record encryption keys live in Rails encrypted
credentials — keep `config/master.key` safe and out of the repo.

### Making yourself the first admin

There is a chicken-and-egg problem: promoting an admin requires the admin
panel, which requires being an admin. Put your email in
`BOOTSTRAP_ADMIN_EMAILS` before your first sign-in. After that, admins promote
each other from the panel. The last remaining admin cannot demote themselves.

---

## How it fits together

```
User ──< Project ──< HackatimeLink
                        (a named Hackatime project + cached seconds)
Setting  (singleton: submission lock, program-wide start date, patch notes)
```

- **Identity** is the OIDC `sub` claim from Hack Club Auth, not email — email
  can change. Slack ID, verification status and YSWS eligibility come from
  Hack Club's custom scopes and may be refused for community apps, in which
  case those fields stay null and nothing breaks.
- **Hackatime** is a separate, optional OAuth handshake layered on an existing
  session. It never creates or identifies a user.
- **Every button that starts a handshake** goes through
  `ApplicationHelper#provider_button_options`, which supplies `method: :post`
  (OmniAuth is configured POST-only, so a third-party page cannot kick a user
  through a login round-trip) and `data-turbo="false"`. The second one is
  load-bearing: the request phase answers with a 302 to the provider's origin,
  and Turbo submits forms over `fetch`, which cannot hand a cross-origin
  redirect back to the page — so with Turbo on, the sign-in button silently
  does nothing at all. An integration test asserts the attribute on all of
  them, because the failure is invisible.
- **Counted time** is cached on `HackatimeLink`, refreshed by
  `Hackatime::Refresher`, and never fetched during a page render — a slow
  Hackatime cannot take a page down.

### The counting window

Only Hackatime time logged on or after a start date counts. That date is
**admin-controlled**:

1. `Setting#default_hackatime_start_on` — the program-wide default.
2. `User#hackatime_start_on` — a per-user override, editable on the user's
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
— **a model validation, not a controller check** — so console work and any
future API endpoint are covered too. Admins bypass it explicitly via
`bypass_submission_lock`, which is single-use and clears after the save it was
set for.

### Patch notes

`Setting#patch_notes` is free text an admin publishes from the dashboard. The
notice key in the corner of every page shows it, with a dot until the reader
opens it — which is why `patch_notes_published_at` is stamped on a `before_save`
guarded by `patch_notes_changed?`. Stamping it on every save would relight the
dot for everyone each time an admin touched an unrelated setting. The browser
remembers what it has read in `localStorage`; nothing is stored server-side.

---

## The front gate

The signed-out home page is a game's main menu, not a landing page: one screen,
the wordmark, and one button. Behind it is `hearth_controller.js` — a Doom-style
fire simulated as heat in a typed array, rendered as ASCII, and coloured by a
gradient clipped to the glyphs so it costs one `textContent` write per frame.
Mousing across it shoves heat at the cursor and throws sparks; clicking pops a
burst wherever it lands, including up in the empty sky where hovering
deliberately does nothing.

The gradient's stops are placed against the controller's `reach` value — how far
up the frame the flame climbs. Change one and you have to change the other, or
the top of the fire renders as dark maroon noise.

The fire burns against `public/hero.jpg` — the Voyage key art — rather than flat
black, under `.hearth__dim`. That dimmer is load-bearing, not mood: the painting
is pale pink and the flame's gradient runs to near-white at its base, so at
anything near full brightness the two cancel out and there is no visible fire.
Two things to know before swapping the art:

- It is displayed with plain `object-fit: cover`, so the whole frame is in play —
  including the artwork's own "hack club Voyage" wordmark and NYX cartouche,
  which sit across the middle and land behind THE KEEP. The dimmer knocks them a
  long way back. To crop past them instead, scale `.hearth__scene img` up with
  `transform-origin: 50% 100%` so the zoom stays anchored to the bottom edge.
- It lives in `public/`, so it is served as `/hero.jpg` with **no digest** — a
  replacement of the same name will be cached by browsers that already have it.
  Moving it into `app/assets/images` would buy fingerprinting.

Keep scrolling and the fire burns down onto a map of the marchlands, with a
letter from the local lord dropped on it at an angle. There is deliberately no
"scroll down" button, and the map does not fade in: the hearth is a viewport and
a bit tall (`116dvh`, padded back by the overhang so the wordmark still centres
in the first screen), the map section is pulled up by that same overhang so its
top edge lands exactly on the fold, and `z-index` puts the flames over it. So
the front gate is dark to the bottom of screen one and the fire carries on down
over the top of the map, thinned out across the whole overhang — otherwise the
flame's base, which is its densest row, would stop dead in a straight line.

That fade band is `--hearth-fade`, declared once on `.hearth` and inherited by
every opaque layer inside it: the flames, the hero art and the dimmer all have
to stop being opaque over exactly the same distance or the seam reappears as a
hard edge in one of them. The glow is the one exception — it hangs below the
section, so its own box is the wrong ruler and it measures the same two lines in
absolute `vh` instead. Left unmasked, `overflow: hidden` clipped it mid-strength
and drew a warm band across the top of the map.

Two earlier versions are worth not repeating: fading the whole map in over the
seam read as a washed-out band across the top of it, and sliding the map up
*above* the fold instead put its bright vellum directly behind the near-white
base of the flame, which read as a solid block.

The map itself is a placeholder off placehold.co, named once in
`Keep::MAP_PLACEHOLDER_URL`. It is remote on purpose — nothing committed here
pretends to be the map — so dropping in the real art is one line. Whatever
replaces it gets cropped with `object-fit: cover` to whatever shape the
viewport is, so keep the interesting parts away from the edges.

---

## The corner

Two things are pinned to the top-right of **every** page, rendered from the
layout rather than from any view, and both at body level so no page's stacking
or overflow can trap them:

- **`Ui::TitleBarComponent`** — the glyph keys: patch notes, a ? holding the
  three steps, and settings. They started on the home page and now follow the
  visitor in, so whatever they learned to reach for on the way through the door
  is still in the same corner afterwards. `menu_controller.js` owns the whole
  bar rather than one controller per key, because the panels are mutually
  exclusive — opening one has to close the others, and that is only cheap if a
  single object knows about all of them.
- **`Ui::FlashComponent`** — notifications, stacked under the keys, each with a
  dismiss ✕ (`toast_controller.js`). They were inline banners inside `<main>`,
  which meant every flash shoved the page down around whatever was being read.
  Nothing auto-dismisses: half of these carry a failure someone needs to
  actually read. Dismissal removes the element outright rather than animating
  out, because `animationend` never fires under `prefers-reduced-motion` and a
  ✕ that sometimes does nothing is worse than a missing fade.

A toast paints an opaque `night-800` base and takes its tone colour from a
`--toast-tint` custom property rather than a `bg-*` utility. That is not
fussiness: utilities outrank `@layer components`, so a `bg-*` tone would
*replace* the opaque base instead of tinting it, and the map and the fire would
show straight through the notification.
---

## The design system

Everything visual lives in two places:

- **`app/assets/tailwind/application.css`** — the whole palette, type stack,
  shadows and radii as `@theme` tokens, plus the gamified chrome the whole kit
  is built from — `plate` (a chamfered panel, with `rivets`, `plate-sunken`,
  `plate-warning`, `plate-success` and `plate-strip`), `banner` /
  `banner-quiet` (nameplates), `btn-key` (a button you can press), `chip`,
  `rule-fade` and `text-gilded`. No view hardcodes a hex value.

  The chamfer is a `clip-path`, which cuts through a normal CSS `border` and
  leaves the diagonals bare — so a plate paints its edge as its own background
  and lays the fill on a pseudo-element inset by the edge width. Same reason
  depth comes from `filter: drop-shadow` rather than `box-shadow`: a shadow
  would be clipped away with the corners.
- **`app/components/ui/`** — the component set: `ButtonComponent`,
  `PanelComponent`, `FieldComponent`, `BadgeComponent`, `FlashComponent`,
  `EmptyStateComponent`, `PageHeaderComponent`, `StatComponent`,
  `NavComponent`, `DefinitionListComponent`, `TitleBarComponent`.

A redesign is an edit to the token block and, at most, the component classes.
Views compose components; they do not style.

Two domain components — `ProjectCardComponent` and `HackatimePickerComponent` —
sit alongside them so the participant and admin views render submissions
identically.

Program naming (the wordmark, tagline and the three steps behind the ? key) is
in `config/initializers/branding.rb`.

### Fonts

Titles use **GreenGoth**, a blackletter display face
([Fontesk](https://fontesk.com/greengoth-font/), by Dimitri Antonov, listed
free for commercial use, which permits self-hosting). **The font file is not
committed** — see [`app/assets/fonts/README.md`](app/assets/fonts/README.md)
for the one-step install. Without it the app renders fine on a serif fallback
stack; only the gothic flavour is missing.

Body copy is **Domine**, a serif, because blackletter at paragraph sizes is
unreadable. **Caveat** (`font-hand`) is the one hand, and it is scoped to text
that is meant to read as written by someone in the world rather than by the
site — today that is the lord's letter on the map and nothing else. There is no
sans-serif anywhere in the design — `--font-sans` and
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

No test touches the network — WebMock blocks it and OmniAuth runs in test mode.

The suite deliberately covers the things that would be expensive to get wrong:
admin authorization on **every** admin route (enumerated, so a new route that
forgets `Admin::BaseController` fails), screenshot content-type rejection, the
submission lock on create *and* update, the start-date window reaching the
Hackatime request, and sign-in creating then re-finding the same user.

`test/system/walkthrough_test.rb` renders every page in headless Firefox and
saves screenshots — proof the app paints, not just that the ERB parsed.
