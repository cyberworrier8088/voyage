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
| `HACKATIME_CLIENT_ID` / `_SECRET` | <https://hackatime.hackclub.com/oauth/applications>. Mark it confidential; redirect URI `{APP_URL}/auth/hackatime/callback` |
| `HACKCLUB_AUTH_URL` | Defaults to the staging instance outside production. Set to `https://auth.hackclub.com` for the real thing. |
| `BOOTSTRAP_ADMIN_EMAILS` | Comma-separated. These become super admins on first sign-in, *if* the provider sends an email claim, which for this app it may not. |
| `BOOTSTRAP_ADMIN_HCA_IDS` | Same, matched on the `sub` claim (`ident!abc123`), which always arrives. Prefer this. |
| `APP_URL` | The origin this app is reached on, scheme included. Every OAuth `redirect_uri` is built from it, and production refuses a request for any other `Host`. Required in production. |
| `APP_HOSTS` | Comma-separated extra host names a deployment answers on, if it answers on more than one. |

`.env` is gitignored. Active Record encryption keys live in Rails encrypted
credentials. Keep `config/master.key` safe and out of the repo.

### Roles

Four of them, on `User#role`, each a superset of the one before it:

| Role | Can |
|---|---|
| `participant` | ship their own submissions. The default. |
| `reviewer` | that, plus the review panel at `/review`, reached through `/admin`. Nothing else in `/admin`. |
| `admin` | that, plus the whole admin area: users, settings, editing any submission. |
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
restart, and sign in again. The promotion happens on account *creation*, so it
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
  Do not add a scope to make a missing field appear. Read RESEARCH.md §2,
  which has the one-liner that measures what the app is actually allowed. Claims
  that do not arrive leave their columns null and nothing breaks.
- **`verification_status` is read-only in this app.** It is what Hack Club Auth
  says was checked about a real person, and there is no field for it on the
  admin form: an admin typing over it would destroy the only record of what was
  actually verified. `users.aged_out` is the override that exists instead. It is
  Voyage's own flag, for somebody who turns 19 mid-round: `User#can_start_projects?`
  goes false, `Project` refuses a new record on create, and `ProjectsController`
  turns them away from `new` and `create`. Everything else stays open:
  editing, shipping, and spending what they earned, because the work was
  started while they were eligible.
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

### Onboarding

Two steps between the front gate and the rest of the app, held by
`require_onboarding!` in `ApplicationController` and a single integer column on
the user. There is no wizard object and no state machine gem.

It starts before there is an account. "☞ enter ☜" on the front gate opens the
first scene for a complete stranger, and `Onboarding::Applicant` holds their answers
in the encrypted session until there is a row to write them to. Nothing about a
visitor touches the database until they have a Hack Club account, and the ask
for one comes at the very end, after Aldren has offered the quest and they have
said yes: an account is what a prize needs somewhere to go, so it is asked for
at the moment it means something rather than on the first screen. `Applicant` hands out a
real `User`, saved or unsaved, so the scene, the form and the validations all
work against one object; `Applicant#save` drops errors on the attributes a visitor
has no way to fill in yet. `sign_in` calls `reset_session`, so
`SessionsController#create` reads the bag before signing in and writes it back
afterwards, then `Applicant.apply` folds it into the new row.

It is played rather than filled in, and none of it is written in Ruby. Each step
is a visual-novel scene. `Ui::SceneComponent` draws a backdrop over the whole
window, stands Aldren (whose letter is the premise of the whole app, on the
front gate) in front of it, and puts one line of his dialogue at a time in a
text box pinned across the bottom. You click the box to advance; when he has
asked his question, a panel opens over the scene with the form in it. A beat can
name a backdrop, and the stage moves rooms as the scene reaches it, which is how
the last step walks from the workbench to the tally of hours to the hall without
three pages.

Where a scene has answers to pick from, the question hands the floor over: the
options stack vertically, arrow keys move between them (a roving tabindex, so
the menu is one tab stop rather than four), and picking one writes your line
into the box and his reply behind it. The character step is the one that has
them. The three real answers each set the calling they imply, which you can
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
written, because it is source rather than user input. `starring(you: {...})`
recasts a copy for the person reading, which is how a script written once gets
played by whoever turned up.

A new scenario is a new file in `config/scenes` and no Ruby at all: the
scene component, the Stimulus controller and the CSS are already general. What
stays in Ruby is deciding which recap applies, because that has rules behind it;
the sentences themselves live in the file under `beats`. `Dialogue.paths` is an
array, so the
test suite adds `test/fixtures/scenes` and plays a scenario the app has never
heard of.

Whichever of the two is talking is lit and the other dims back into the room.
Before the character step is done there is no name and no face, so the nameplate
says "You" over an empty portrait and gains both the moment you choose them,
which is exactly what he is asking about. Each answered step comes back as an
opening beat of the next one, in whichever voice owns it
(`OnboardingHelper#answer_line`): who you are is yours to say, and what he made
of it is his.

`scene_controller.js` is an enhancement, not the page. The server renders every
line at once, each labelled with who said it, and the panel open underneath;
`connect()` adds `scene--js`, which is what folds that down to one line and a
click. With the controller dead the whole scene is a single read, and the form
still works. Coming back to a step you have already answered, after a failed
submit or a roll of the dice or a back button, opens the panel straight away
rather than replaying four lines you have read.

1. **Who you are.** Name, kin, calling, portrait.
2. **The quest.** Aldren explains what a project is, why the hours have to be
   visible, and what it pays, walking the scene through three backdrops as he
   goes, and then offers it rather than collecting it: "So. Will you take it?"
   Saying yes is the whole step. Saying "I am not sure I can" gets three plain
   sentences back, that nobody here had built one before their first one, that
   there are people in the Slack who answer questions all day, and that small
   counts, and then he asks again.

   The step has three faces, resolved from `(accepted?, signed_in?)` rather than
   from another column or another route: the offer, then the ask for an account
   for somebody who said yes without one, then the last screen, which carries
   the public-profile switch and the button into the keep. A refresh never loses
   the yes, and a stranger's yes is exactly what triggers the sign-in.

Nothing is built during onboarding. The first project is made on
`/projects/new` like every one after it, so the form has one owner, and the
walkthrough is what carries somebody from the last scene to it.

The walk runs in three legs, form first. Finishing onboarding redirects to
`/projects/new`, where `.gate` covers the window with one question, "do you
know what you want to build", and nothing behind it is reachable until it is
answered. Somebody who says no is offered a personal website and the guide at
<https://tribute.athena.hackclub.com>, with the title typed in for them. Only
then does `Ui::TourComponent::FORM_STEPS` render: the first project asks for a
title and a sentence, leaves the screenshot panel out, says the Hackatime link
is optional, and explains what Hackatime is before anybody is asked to connect
it. Two of those steps do not let go. The first names `require:` fields, so
Next stays disabled until the title and the description have something in them,
and the Hackatime and Submit steps use `hold: true`, so the only way on is to
press what the card points at. `draft_keeper_controller.js` keeps the half
written form in sessionStorage across the OAuth round trip, and the connect
form posts an `origin` so Hackatime comes back to the form rather than to
`/projects`.

Submitting lands on the project's own page, where `SHOW_STEPS` says what the
page is, points at Ship it and says not yet, and then holds on `.sidebar__home`:
the only way on is to go home. `Quests` still pins **Make your first project**
to the top of the board there, now ticked, because `pin_first_project?` holds
it there until the walkthrough is over. `HOME_STEPS` opens on that
finished card as a payoff, walks the boards and the corners, and ends on
`.next-step`, the one card that answers "what do I do now". Anybody who reaches
`/home` without a project instead gets `FIRST_QUEST_STEP`, the old held step
that points at the lit quest and will not let go until it is pressed.

`DEVLOG_STEPS` is a second, shorter walk, on a submission's own page and only
once the first one is behind them: the next step on the home page sends them
back to the submission, and the walk explains devlogs when they get there. Each
walk has a column of its own on `users` rather than a set of keys in one row
(`TourComponent::SEEN_COLUMNS`), and `POST /tour?key=devlog` is what marks it
seen. Only the first walk pays: being shown round once is what finishes
onboarding, and the rest are explanations.

"⚄ Roll the bones" fills a step in server-side, through the same `Onboarding`
methods the form validates against, so the dice cannot invent a character the
form would refuse. A property test rolls twenty of each and asserts they all
pass. The last step has nothing to roll and says so.

All the art is placeholder and admits it: flat SVGs in `public/portraits/` and
`public/backgrounds/`, labelled as placeholders in the drawing itself. The two
that stand in the scene, the unknown portrait and Aldren's, are drawn in the
same hand, a square bust in a thin frame, so an unreplaced one is obvious.
Replacing one is replacing a file, and the scene file is where the paths are
written.

### The counting window

Only Hackatime time logged on or after a start date counts. That date is
admin-controlled:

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
(a model validation, not a controller check), so console work and any
future API endpoint are covered too. Admins bypass it explicitly via
`bypass_submission_lock`, which is single-use and clears after the save it was
set for.

### Review, and the paper trail

A submission moves `draft → submitted → (rejected → submitted)* → approved`.
`Project#ship!` is the only way in, and it serves both the first hand-in and
every one after a rejection, so a rejection is not a terminal state: it is the
work back in its owner's hands with the reason attached.

A repository URL and a demo URL are both required to ship, validated in the
`:ship` context so a draft can still be saved without them. Joe refuses a
submission with no code link and a reviewer with no demo has nothing to open, so
a ship missing either is a submission that cannot get through its own review.
The rule is on the transition and not on every save, which leaves submissions
from before it editable and payable rather than frozen by a validation they
cannot satisfy. `Project#missing_to_ship` is what the page says instead of
drawing the ship button.

Everything that happens to a submission is a row in `project_events`, and the
trail is the feature rather than a log:

| `kind` | Written by | Visible to |
|---|---|---|
| `shipped` / `reshipped` | the participant, via `ship!` | everyone |
| `commented` | a reviewer, either way | depends on `visibility` |
| `rejected` / `approved` | a reviewer, via `decide!` | everyone |
| `justified` | a reviewer, alongside an approval | reviewers and admins |
| `edited` | anyone whose save changed a trailed field | reviewers and admins |
| `devlogged` | the participant, when they post a devlog | everyone |

Four things are worth knowing about it:

- **Append-only.** `ProjectEvent#readonly?` is `persisted?`, and the table has
  no `updated_at`. Nothing rewrites history, so nothing has to be trusted not
  to. This is why there is no `paper_trail` gem here: one typed, ordered,
  per-row-visible table is both the audit log and the thing the UI renders,
  and adding a second history mechanism would mean two.
- **Visibility is chosen by picking a collection, never by hiding a row.**
  `Project#shared_events` is what the participant's page renders and
  `Project#events` is what the reviewers' page renders; `TimelineComponent`
  has no idea who is reading. An approval therefore writes **two** rows, the
  public verdict and the internal justification, rather than one row with two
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
nobody reviews their own work, super admins excepted
(`User#can_review_own_work?`) because somebody has to be able to finish a
submission nobody else can reach. Those rules have to come back attached to the
field that is missing with the half-written text still in the box, which is
what a form object is for. `approve!`/`reject!` are the mechanism and assume
they have been given what they need.

Reviewing is deliberately exempt from the submission lock. `decide!` sets
`bypass_submission_lock` and `ship!` does not, because reviewing is exactly what
happens after a round closes.

### Devlogs

A devlog is a few lines on what somebody has built since the last one, posted on
their own submission's page and worth coins if a reviewer counts it. Optional
from end to end: a submission with none is approved and paid exactly as it would
have been, and the panel says so before it says anything else.

Two gates, both measured in tracked time, and `Devlog.gate` is the only place
either is written down. It returns nil when the slot is open and the sentence to
show when it is not, so the form and the validation that would refuse it cannot
drift apart:

- three hours tracked on the submission before its first devlog
  (`Devlog::PROJECT_MINIMUM_SECONDS`)
- eight hours of the writer's tracked time since their previous devlog anywhere
  (`Setting#devlog_interval_seconds`, so a round can move it)

Hours are a gate and never a rate. Seventy hours and eight hours pay the same;
more of them only ever opens the next slot sooner. `seconds_at` is stamped when
the devlog is written, so one written today cannot be cheapened by hours logged
tomorrow.

**Approving one is not paying it.** `Devlog#approve!` records the reviewer's
answer, and `Project#grant_release!` pays every approved devlog under a
submission at the moment the submission's own reward is released. A devlog is
paid for work on a submission that got through, so the submission getting
through is the moment. The exception is a devlog answered *after* that release,
which has no later moment to wait for and is paid on the spot; both paths go
through `Devlog#pay!`, which is idempotent on the devlog, so one that has been
paid is never paid twice.

**A reviewer answers every devlog in the round before they can decide the
submission.** `Project#devlogs_this_round` is everything written since the last
verdict, and `ReviewDecision` refuses a verdict of either kind while any of them
is pending. The round is anchored on the verdict and not on `shipped_at`,
because a devlog written the day before a reship came in first and is still work
this round has to answer for. A rejection needs a reason, the same as a
submission's.

The devlog itself writes a shared `devlogged` event when it is posted rather
than when it is answered, so the history on a submission's page shows a devlog
while it is still waiting. On the review panel, `TimelineComponent`'s
`filterable:` tick narrows that history to the ships and the devlogs, which is
the work rather than the paperwork about it.

### The hours a submission is approved for

A verdict decides whether the work counts. `HourReview` decides how many hours
it counts *for*, one row per approval round, and two rules do most of the work
before a reviewer types anything:

- **AI-coded time counts for a third of itself.** Hackatime splits time by
  activity category, and `Hackatime::Refresher` caches the `ai coding` slice on
  each `hackatime_links` row beside the total. Hackatime spells that category
  with a space and answers zero for a name it does not know, so the name lives
  in `HackatimeLink::AI_CATEGORIES` and nowhere else. `HourReview::AI_SHARE` is the
  fraction, in one place, and the review panel says so in as many words above
  the box. A reviewer can switch the reduction off for a round.
- **A round only ever covers the hours tracked since the round before it.**
  `tracked_seconds` and `ai_seconds` on each row are cumulative high-water
  marks, and the window is the difference. A project that tracked 45h and was
  approved for 30h, then came back at 60h, is reviewed for the 15 new hours and
  not for 30: the earlier round's 15h deduction is permanent, and a reship
  cannot quietly undo it.

The box arrives pre-filled with the answer. Moving it, by typing a different
number or by switching the AI reduction off, requires one line saying why,
which is refused at the form (`ReviewDecision`) and again at the record
(`HourReview`), and lands in the review history as an internal `hours` entry
alongside the verdict.

Once a submission has passed **both** stages of review, `Project#export_hours!`
enqueues `YswsExportJob`, which writes the round to the programme's YSWS
submission base. Two fields: the approved hours in `Optional - Override Hours
Spent`, and `Optional - Override Hours Spent Justification` carrying the whole
review, built by `Airtable::YswsRow` in five bracketed blocks: what was handed
in, how the hours got to the number they are, the ship review, the integrity
check, and links back to the submission and to its review. The two stages are
separate blocks because the row carries both and a reader has to be able to
tell which one a line came from. The second is called the integrity check
there, as it is everywhere a participant or an organiser can read. "Fraud
review" is the name it has inside this codebase and nowhere else.
The reviewer's line about the hours sits between a `[REVIEWER REASONING]` line
and a matching `[END REVIEWER REASONING]` line rather than being marked line by
line, because an answer can run to several paragraphs. What the reviewer wrote
*to the participant* is not exported: it is written to them, and the link at the
bottom of the row is how anybody else reads it. One record per round, and a reship's record names
the record before it, so the base reads as a history rather than a state.

A rejection approves no hours, so the hours box disappears with the verdict,
nothing is written to `hour_reviews`, and nothing is exported. Its internal note
is optional, unlike an approval's.

### Errors

`ErrorReport` is the short list of failures an admin has to do something about,
at `/admin/error_reports` and in a panel on the overview: an export that never
reached Airtable, a submission that never reached Joe. `ApplicationJob` records
anything a job raises and re-raises it, and `YswsExportJob` records again when
its five goes are used up, because `retry_on` with a block does not re-raise, so
without that a lost export would be silent.

Rows are deduplicated on a fingerprint of the source and the message with the
digits blanked out, so one broken integration is one row with a count rather
than a page of the same line. Dismissing sets `dismissed_at`; the same failure
happening again clears it, because a recurrence is not something anybody dealt
with.

### Patch notes

`Setting#patch_notes` is free text an admin publishes from the dashboard. The
notice button in the sidebar, on every page, shows it, with a dot until the reader
opens it, which is why `patch_notes_published_at` is stamped on a `before_save`
guarded by `patch_notes_changed?`. Stamping it on every save would relight the
dot for everyone each time an admin touched an unrelated setting. The browser
remembers what it has read in `localStorage`; nothing is stored server-side.

### The Airtable export

The people running a round work out of Airtable, so `AirtableSyncJob` keeps a
copy of who is taking part and when each of them reached a checkpoint. It is a
copy: nothing is ever read back, and this database stays the truth.

A quest is either public or internal. A public one is on the board and pays what
it says. An internal one is a checkpoint for the organisers: never drawn, never
paid, and in the export only. They are separate arrays in `Quests` because the
rotation divides by `CATALOGUE.length`, so mixing them would reshuffle every
board that already exists.

`bin/rails airtable:setup` creates the tables using the same token that writes
the rows, and adds a column when a quest is added. It never renames, retypes or
deletes anything: the base is shared with people outside this app.

Country and birthday come from the `address` and `birthdate` claims and are
never rendered outside the admin area. The default scope list does not ask for
them, so a deployment that wants them asks through `HACKCLUB_SCOPES` on a
registration that grants them, and everywhere else the columns stay null.

[docs/airtable.md](docs/airtable.md) has the field names and the cadence.

### Security

Four things worth knowing before changing them.

**The webhook is the only route a stranger can reach, and it pays out.** An
outcome of `approved` on `POST /webhooks/fraud/outcome` runs
`Project#record_integrity!` into `#release_reward!`, which grants coins. It is
guarded by a token, which is `FRAUD_WEBHOOK_TOKEN` or, unset, the fraud API key.
Joe is configured with a URL and nothing else, so the secret it already has is
the secret it sends back. **Production refuses to boot without one.** To run
without the webhook on purpose, set `FRAUD_WEBHOOK_DISABLED=1`, which closes the
route rather than opening it. With no token and no flag, development leaves the
route open so the flow can be exercised locally.

The token arrives as a path segment, because that is all Joe can send.
`lib/webhook_token_in_path.rb` lifts it into an `X-Webhook-Token` header before
`Rails::Rack::Logger` runs, because Rails filters the query string out of the log
line but never the path. A caller that can set headers should send the header and
skip the path.

**Production only answers to its own host.** `config.hosts` is the host from
`APP_URL` plus anything in `APP_HOSTS`. Rails installs no default list in
production, and the `Host` it is sent goes into every absolute URL it builds:
the unfurl tags, the links in DMs, the OAuth callbacks. `/up` is excluded,
because a health check is dialled by IP.

**The Content-Security-Policy is enforced, with no `unsafe-inline` for script.**
It can be, because there is no inline `<script>` and no `style=""` in any view,
and every dependency is pinned through the importmap and vendored. The importmap
and the module script that boots the app are nonced. Two concessions, both
written down in `config/initializers/content_security_policy.rb`:
`style-src-attr` allows style attributes, because a nonce cannot be attached to
an attribute and Turbo sets one on its progress bar; and `frame-ancestors` is
`'self'`, because the mobile suite renders every screen in an iframe of this
same app. `CSP_REPORT_ONLY=1` watches instead of blocking, if a later dependency
needs room.

**Rate limits are ceilings on abuse, not quotas.** `Throttling#throttle` is
`rate_limit` with the store from `config/initializers/rate_limiting.rb`, which is
named rather than left to `Rails.cache` because the test environment's null store
would make every limit unreachable and untestable. The limits: the webhook (300
a minute by IP, high because Joe does not retry and a 429 is a lost outcome), the
sign-in callback (60), the public profile and its share card (120 each, which is
the other half of what stops a stranger enumerating names), and the two admin
list pages (120, keyed by admin rather than by IP). The count is shared between
Puma workers on a machine and not between machines.

---

## The front gate

The home page is a game's main menu rather than a landing page: one screen, the
wordmark, one control.

Two screens, an address each: the gate is `/`, [the overview](#the-overview) is
`/home`. A session does not get bounced off the gate. The fire and the lord's
letter are the pitch, and somebody already signed in is allowed to come back and
look at them, the way a main menu is still there after you have a save file.
What a session changes is the one control: the email question becomes a link
to `/home`, because there is nothing left to ask.

Signing in goes straight to `/home` rather than through the gate, though. That
is the fallback destination only, so a visitor bounced off a deep link still
lands where they were headed.

They shared `/` at first, one action rendering whichever screen `signed_in?`
said to. That worked, but the app's home screen had no address of its own: it
could not be linked to, could not be bookmarked as itself, and could not be
told apart from the gate in a redirect or a log line. The redirect makes the
same decision in the one place it belongs, and leaves each screen a name.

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

Signed out, it is an email field and a button. Signed in, it is a plain link
to the submissions, because there is nothing left to ask and the form would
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
black. `.hearth__dim` sits between them, and it is a ramp rather than a wash:
fully transparent across the sky, coming on only around the height the flames
reach, and near-opaque by the base. A flat 60% wash over the whole section was
the first attempt and it is a blunt instrument; the fire only needs darkness
where the fire is, and holding the entire painting down to buy that throws away
the top two-thirds of the artwork for nothing.

Its stops are in `vh`, not percentages, for the same reason the glow's are: the
section is `116dvh`, so a percentage is measured against a bottom edge 16vh
below the fold and most of the ramp lands on screen nobody is looking at.

Two things to know before swapping the art:

- It is displayed with plain `object-fit: cover`, so the whole frame is in play,
  including the artwork's own "hack club Voyage" wordmark and NYX cartouche,
  which sit across the middle behind the logo. To crop past them instead, scale
  `.hearth__scene img` up with `transform-origin: 50% 100%` so the zoom stays
  anchored to the bottom edge.
- It lives in `public/`, so it is served as `/hero.jpg` with no digest, so a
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

## The sidebar

One column of glyph links floating down the left edge of every page you can
navigate from, rendered from the layout by `Ui::SidebarComponent`. It answers one
question, "where can I go", and nothing else: what the app has to say about
itself is in [the corner](#the-corners), and who you are is in the opposite one.

It replaced the signpost, an 18rem sidebar of timber cards. That was a real
column in the layout, which meant that below `64rem` it had to become an
off-canvas drawer behind a ☰: a `<details open>`, a scrim, a controller, an
`inert` seal over the rest of the body, a `turbo:before-cache` handler to stop
the back button restoring an open drawer, and one breakpoint spelled once in the
stylesheet and again in JavaScript. A column narrow enough to float never needed
to get out of the way, so none of that survives; `signpost_controller.js` is
gone entirely.

- **No breakpoint changes the shape of anything.** The sidebar on a phone is the
  sidebar on a desk with smaller captions. `--sidebar-link`, `--sidebar-name` and
  `--sidebar-float` are the only things that move, and `--sidebar-lane` is derived
  from the last two rather than typed, so retuning either cannot leave the
  page's gutter behind. A system test on a 390px screen asserts every
  destination is on screen on arrival with nothing opened.
- **It floats rather than sits against the frame.** `--sidebar-float` is the
  padding on `.sidebar__stack`, the same on both sides, which is why the lane is
  just the link plus twice it.
- **The body reserves the lane, and only when there is a sidebar to reserve it
  for.** `body:has(.sidebar) { padding-left: var(--sidebar-lane) }`, so a full-bleed
  page cannot forget to leave space and end up with its heading under the sidebar links.
  The front gate, which has no destinations and so draws no sidebar, does not
  get an empty 5rem strip down one side of a screen meant to run edge to edge.
  `:has` is load-bearing here rather than a flourish, and safe to lean on:
  `allow_browser versions: :modern` already refuses every browser without it. A
  system test measures the page's left edge against the sidebar's own right edge
  rather than against a number copied out of the CSS.
- **The sidebar itself passes the pointer through** (`pointer-events: none`, with
  the links taking it back). A 100dvh strip laid down the side would otherwise
  swallow the clicks that throw sparks off the fire on the gate.
- **Every link carries its name as real text**, always on, at every width. Not a
  tooltip and not a label that slides out beside it: a caption that only appears
  under a pointer is information a touch screen never gets. It is also the link's
  accessible name, so what a screen reader announces is the string everyone else
  is reading. That is why no link in the sidebar carries an `aria-label`, and why
  the tests assert the caption rather than a second name for the same thing.
- **The links are `.sidebar__link card`**, chamfered with `clip-path`, which clips
  everything the element paints. So a caption wider than its link is not a
  caption hanging over the edge, it is one with its end cut off, and nothing in
  the DOM says so. A system test measures every caption against its link.
- **The one role-locked destination sits below a rule of its own.** Admin is a
  page you can open because of what your account is, not one everybody shares, and
  `Key#gated` is what marks it. The rule says so to whoever can see it; a second
  `<nav>` landmark named *Staff* is what says it to whoever cannot, which is why
  the tests assert the two named landmarks and not the presence of a decorative
  div. Anyone who can review sees the link, because `/admin` is how they reach
  the queue.
- **The sidebar is the same list of places on every page, admin included.** The
  admin layout renders `sidebar_links`, not a set of its own. Users, projects,
  review, errors and config are links on `/admin` (`admin_links`, filtered by
  role), drawn in the page rather than in the column, so nothing under the
  reader moves when they cross into the staff half of the app. Every page under
  the panel carries "Back to the admin panel", drawn once in the layout.
  `/admin/config` holds the three programme-wide settings (whether submissions
  are open, the Hackatime period, and the patch notes) off the overview,
  because they are things an admin changes rather than things an admin reads.
- **Signed out, and mid-onboarding, there is no sidebar at all.** Onboarding opts
  out through `sidebar_links?`: its links all point at rooms you cannot use until
  it is finished. Settings and the way out are not part of the flow and are not
  hostage to it. Neither was ever in the sidebar.

## The overview

What you land on once you are signed in: the map full-bleed and a greeting in
the corner. It used to own a sidebar of its own down the right-hand edge, plus a
dialog that sidebar opened; both are gone.

Inventory, coins and the leaderboard are real routes (`/inventory`, `/coins`,
`/leaderboard`), reachable from the sidebar on every page. Inventory is the badge
grid, coins is the rank, the coin total and the ledger, and the
leaderboard shows your own records only: it is deliberately not wired to a
ranking of people, because the moment it ranks people it needs an answer for
what it ranks on and who is allowed to appear on it, and neither is settled.

They used to open in a `<dialog>` over whichever page you were on, loaded
through a Turbo frame aimed at those same addresses, with a **⤢ Fullscreen**
link that turned the panel into the page. It worked, and it is gone on purpose.
A page you can be *on* has a URL you can send somebody, a back button that
means what it says, and one rendering instead of two that had to be stopped
from disagreeing. The sidebar can also mark which one you are in, which the dialog
could never do, because it opened over the map without the sidebar ever moving.
`Ui::HudComponent` is what is left: the shape those three pages share, a
`Ui::PageHeaderComponent` (the only thing in the app that renders an `<h1>`)
plus a **← The Marchlands** link, because a page whose only exit is the app's
own furniture reads as one with no way out of itself.

The map is the same picture and the same CSS as the one under the front gate.
`.overview__map` shares `.marchlands__map`'s rule outright. What differs is the
scrim: it has to make the greeting readable, and the corner wash that does that
on a wide screen is a small ellipse in a tall narrow box, so below `64rem` it
becomes a band across the top instead.

---

## The corners

Three things are pinned over every page, rendered from the layout rather than
from any view, and at body level so no page's stacking or overflow can trap
them. All three live in one `Ui::SidebarComponent` render, not because they are
one piece of furniture, but because `menu_controller.js` has to own every panel
from a single Stimulus scope. Split across two components they would be two
controllers that cannot see each other, and the account panel would open over a
settings panel left standing behind it.

- **Top right: `!`, `?`, `⚙`.** Patch notes, how it works, settings. These are
  not destinations. The sidebar answers "where can I go"; these are the app
  talking about itself, and a column mixing the two is a column you have to
  read rather than scan. Glyph only, so unlike a sidebar link their name is an
  `aria-label`: a caption under a key in a column costs nothing, and three
  captions across a corner would be a toolbar sitting where every page's first
  line of content starts. `.card` clips its children, so the unread dot on the
  notice button is a *sibling* hung off `.sidebar__slot`, not a child.
- **Bottom right: the account.** A pill with the display name in it rather than
  a fourth glyph, because the name is the entire point: a ◈ in a corner does
  not answer "am I still signed in as who I think I am". Its panel opens
  *upward*: anchored to a control on the floor of the screen, one hung below
  would open off the page. The name is clamped, because it is the one thing in
  the app sized by something a stranger typed, and a chamfer clips rather than
  wraps.
- **`Ui::FlashComponent`**: notifications, stacked under the three keys at
  `top: 4.25rem` so a toast never lands on the settings key while telling you
  what it did, each with a dismiss ✕ (`toast_controller.js`). They were inline
  banners inside `<main>`, which meant every flash shoved the page down around
  whatever was being read. Nothing auto-dismisses: half of these carry a failure
  someone needs to actually read. Dismissal removes the element outright rather
  than animating out, because `animationend` never fires under
  `prefers-reduced-motion` and a ✕ that sometimes does nothing is worse than a
  missing fade.

A desk has empty margin in both corners and a phone has none, so below `sm` the
content column takes extra room top and bottom (`--corner-drop` is how far the
bar reaches, stated in terms of the bar rather than as a number that stops being
true when a key changes size). Without it the page's own title opens underneath
the `!` key.

The settings panel grows one extra control in development: **Reset the
database**, which clears every table, purges the uploads and re-runs
`db/seeds.rb`, then signs you out. The account you were using does not survive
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
  is built from: `card` (a chamfered panel, with `card-corners`, `card-sunken`,
  `card-warning`, `card-success` and `card-strip`), `banner` /
  `banner-quiet` (nameplates), `btn` (a button you can press), `chip`,
  `caps-label` (the small-caps label above a value), `tap-target` (an invisible
  44px touch target on a key that draws smaller), `rule-fade` and
  `text-gilded`.

  No view hardcodes a colour, with exactly one exception:
  `Ui::FieldComponent::INPUT_CLASSES` carries
  `shadow-[inset_2px_2px_0_0_rgb(0_0_0/0.6)]`. It is the pressed-in shadow
  inside a field, it is pure black rather than any palette colour because that
  is what "a hole" looks like against every ground the input sits on, and one
  site is under the bar for pulling a token out. Named here rather than left
  for a grep to find, because a rule that is 99% true and unstated is worse
  than one that is stated with its exception. The first time someone finds the
  exception, they stop believing the rule.

  `caps-label` is worth naming because of what it does *not* set. Uppercase
  serif closes up badly, so every field label, column head, stat caption and
  definition term was opening its tracking by hand, and drifting: 0.12em in
  one component and 0.16em in the next, because nobody chose either. The
  number is now `--tracking-caps`, spelled once and shared with the in-world
  speaker names in a scene. Colour stays a utility on the element: it is the
  one part that genuinely varies by ground (muted on a panel, lighter on a
  scene, ember when the sidebar says the app is in development), so the
  class carries the type style and nothing else.

  The chamfer is a `clip-path`, which cuts through a normal CSS `border` and
  leaves the diagonals bare, so a card paints its edge as its own background
  and lays the fill on a pseudo-element inset by the edge width. Same reason
  depth comes from `filter: drop-shadow` rather than `box-shadow`: a shadow
  would be clipped away with the corners.
- **`app/components/ui/`**: the component set: `ButtonComponent`,
  `PanelComponent`, `FieldComponent`, `BadgeComponent`, `FlashComponent`,
  `EmptyStateComponent`, `PageHeaderComponent`, `StatComponent`,
  `SidebarComponent`, `DefinitionListComponent`, `HudComponent`.

On top of that sits the motion layer: four duration tokens and one easing
curve, `lift` / `no-lift` (a card, row or sign you can press, answering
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
free for commercial use, which permits self-hosting). The font file is not
committed; see [`app/assets/fonts/README.md`](app/assets/fonts/README.md)
for the one-step install. Without it the app renders fine on a serif fallback
stack; only the gothic flavour is missing.

Body copy is **Domine**, a serif, because blackletter at paragraph sizes is
unreadable. **Caveat** (`font-hand`) is the one hand, and it is scoped to text
that is meant to read as written by someone in the world rather than by the
site. Today that is the lord's letter on the map and nothing else. There is no
sans-serif anywhere in the design: `--font-sans` and
`--default-font-family` are both redefined to the serif stack so that neither a
stray `font-sans` utility nor Tailwind's preflight can reintroduce one.

Domine and Caveat are served from this origin, out of `app/assets/fonts/`.
They used to arrive through an `@import url("https://fonts.googleapis.com/…")`
at the top of `application.css`, which was wrong twice: it broke the
no-external-asset-hosts rule stated a few lines further up this file, and an
`@import` is the slowest way there is to ask for a font. The browser cannot
discover the URL until it has already fetched and parsed a render-blocking
stylesheet, so the request is a second round trip stacked behind the first.
Both faces are OFL and variable across 400 to 700, so one file covers every
weight the design uses, split latin / latin-ext under `unicode-range` the way
Google's own CSS splits them. An integration test asserts that no stylesheet or
page reaches another host, and it is written against **both** spellings of the
import, because Tailwind rewrites `@import url("x")` to a bare `@import "x"` in
the build and a check for only the first form passes against a stylesheet that
is still calling Google.

### The art

Everything in `public/` is WebP or SVG, and there is no JPEG or PNG fallback
anywhere. That is not a gamble: `allow_browser versions: :modern` in
`ApplicationController` is *defined* by Rails as the set of browsers that
support WebP, so anything that could not decode one has already been turned
away with a 406 before a page renders.

The front gate used to ship about 4.5 MB of images. It now ships under 400 KB,
and none of that came from changing what is on the screen:

| | before | after |
|---|---|---|
| `hero.jpg` → `hero-{1200,1800,2360}.webp` | 3.2 MB, one size | 47 to 135 KB, one of three fetched |
| `hero.png` | 5.7 MB, referenced by nothing | deleted |
| `logo.png` → `logo.webp` | 300 KB | 101 KB |
| `map.svg` | 954 KB | 774 KB |

The map is the one that is still large, and it is worth knowing why it is not
smaller. The obvious suspect is the two WOFF2 fonts base64'd into it, but
those are only 44 KB together. The weight is 877 `<path>` elements holding
733 KB of `d` attribute: the export wrote coordinates to as many as **fourteen**
decimal places. Rounding to one or two took 180 KB off, and a browser render of
the before and after differs by an average of 0.07/255 per pixel, which is
antialiasing. It compresses to about 265 KB on the wire, and Thruster
(already in the `Gemfile`) is what gzips it in production.

Both `<img>`s carry the file's own `1873×975` so the page does not reflow when
it lands, the gate's copy is `loading="lazy"` because it starts a screen below
the fold, and the overview's copy is `fetchpriority="high"` because it is the
largest thing above it.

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
