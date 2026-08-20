# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

**Primary: teenage makers in Hack Club.** They arrive from a Hack Club channel
or a friend, sign in with a Hack Club Auth account they already have, and are
here to get something they built counted. Many are on a phone, at least for the
first visit; many are new to the idea that finishing a project is worth
anything. They are not enterprise users being efficient. They are people who
might bounce if the first screen looks like a form.

**Reviewers** read the queue: a submission plus the hours behind it, and decide
approve or send back with a reason. They work through many in a sitting, so
their screens are about throughput, not delight.

**Admins and super admins** run the round: lock and unlock submissions, set the
program start date, publish patch notes, promote reviewers, and fix records.
The `super_admin` role exists so that "admin" can be granted without granting
the ability to change roles.

## Product Purpose

Voyage is a Hack Club **YSWS** ("You Ship, We Ship") program platform: a
teenager builds and publishes a qualifying project, submits it here with the
Hackatime projects the hours came from, a reviewer approves it, and Hack Club
ships something back.

**This is intended to run as a real program**, with real participants and a
real round, not a prototype or a pitch. Success is a participant finishing and
submitting something they would otherwise have abandoned, and a reviewer being
able to judge it fairly and quickly.

## Positioning

Every YSWS platform is a form with a review queue behind it. Voyage's
difference is that **the program is played rather than filled in.** The
premise is diegetic: Aldren, Lord of the Marchlands, has written asking for
people who can build, and the app is the world that letter came from. Signing
up is a character sheet. Onboarding is a visual-novel scene with a script in
a YAML file, not a wizard. The home screen is a map with your business hung
around its edge.

That is a positioning claim, not decoration: it says the thing being asked of
a teenager (finish something and show it) deserves a ceremony rather than a
form, and a neighbouring program could not copy it without committing to the
same world.

## Operating Context

- **Identity is centralized.** Hack Club Auth (OIDC) is the only way in. The
  `sub` claim is identity; email is not, because email changes. Scopes are
  `openid email verification_status` and nothing else. One unregistered scope
  takes the entire authorization request down, so nobody signs in. See
  RESEARCH.md §2.
- **Hackatime is the evidence, and it is optional to connect.** A separate
  OAuth handshake layered on an existing session; it never creates or
  identifies a user. Counted time is cached, never fetched during a page
  render, so a slow Hackatime cannot take a page down.
- **Hours must fall inside the program window.** A participant may have been
  logging time against a project for months before the round opened, so only
  time after a start date counts, per-participant with a program-wide default.
- **Rounds open and close.** An explicit lock exists so late edits cannot land.
- **Reviewing is a queue.** Longest wait first, ordered on `shipped_at` so a
  resubmission goes to the back of the line rather than back to the position it
  held before it was sent back.

## Capabilities and Constraints

**Confirmed and built:**

- Sign-in via Hack Club Auth; optional Hackatime connection.
- A two-step gated onboarding (character, then the quest) played as
  visual-novel scenes. Character carries a name, a kin, a calling and a
  portrait. The scenes run for a signed-out visitor too, held in the session,
  and a Hack Club account is asked for at the end, once the quest has been
  offered and accepted.
- A one-time walkthrough in three legs. Onboarding hands somebody straight to
  `/projects/new`, where a full-window question asks whether they know what to
  build and the walk takes them through the form. Submitting lands on the
  project's own page, which is where the walk explains what shipping is. From
  there it holds on the way home, and the last leg opens on the first quest
  already ticked and finishes on the card that says what to do next.
- Submissions (`Project`): title, description, screenshot, repo URL, demo URL,
  and the Hackatime projects behind them. States: **draft → submitted →
  approved / rejected**, with resubmission.
- A paper trail (`ProjectEvent`) covering ships, comments, verdicts and edits.
- A reviewer queue with comments and decisions; an admin area for
  users, submissions, and program settings.
- Program settings as a singleton: submission lock, default start date, patch
  notes, and a locked-message.
- A signed-in home screen with a sidebar onto inventory, coins and leaderboard,
  a quest board, and a hall of what everyone has been doing.
- The progression layer: coins and rank from acts, badges, streaks, and an
  ledger on `/coins`.

**Intended, not yet built:** the leaderboard shows a participant their own
records rather than ranking people, because what it would rank on and who is
allowed to appear on it are not settled.

**Explicitly undecided, and not to be invented:**

- **What a participant actually receives for an approved submission.** No rate,
  no hardware, no grant, no prize has been decided. In-world phrasing like
  "rare and exotic prizes" is flavour and must never harden into a claim about
  what will be shipped. The sign-up sticker offer on the front gate is the only
  concrete promise currently made anywhere.
- What the leaderboard ranks on, and who is eligible to appear on it. It is
  deliberately unwired for exactly this reason.
- Round dates, deadlines, and eligibility rules beyond `ysws_eligible` /
  `verification_status` as they arrive from Hack Club Auth.

**Technical constraints that bind future work:** Rails with Hotwire and
importmap, with no bundled JS dependencies and no external asset hosts. Claims that
do not arrive from the provider leave their columns null and nothing breaks.

## Brand Commitments

- The program is **Voyage**, tagline **"Build. Battle. Repeat."** Every
  user-visible name for it lives in `config/initializers/branding.rb`
  (`Keep::`); renaming the site is a change to that file, not a grep.
- The world is fixed: **Aldren, Lord of the Marchlands**, whose letter is the
  premise. Fantasy/RPG register throughout: submissions, a court, a keep, a
  sidebar of glyph keys.
- Voice: in-world but never twee, and never at the cost of clarity. An empty
  state says what will land there and admits nothing has. Error and status copy
  says the true thing first.
- Committed assets in `public/`: the wordmark (`logo.webp`), the hero art, and
  the map (`map.svg`). Titles are set in **GreenGoth**, a blackletter face that
  is deliberately **not committed** to the repo, and the app falls back to a
  serif stack without it.

## Evidence on Hand

- **RESEARCH.md**: first-hand, dated research on what a YSWS program is (§1),
  Hack Club Auth's real scope behaviour measured against the live provider
  rather than its docs (§2, §2a), Hackatime's API and the start-date rule (§3).
  This is primary evidence and should be cited rather than re-derived.
- **docs/design-notes.md**: the architecture and the reasoning behind it.
- **README.md**: setup, environment variables, and the production checklist.
- **docs/game-feel.md**: the interface techniques and where each one landed.
- A test suite that asserts the load-bearing invisible things: reduced motion
  honoured, the focus ring painted, nothing pointer-only, no horizontal
  overflow at 390×844.

**Absences future work must not fabricate:** there are no participants yet, no
submissions, no testimonials, no press, no usage numbers, and no named partner
or sponsor. Nothing may claim a past round happened.

## Product Principles

1. **Played, not filled in.** Ceremony is the product, not a coat of paint on
   it. Where a step could be a form or a scene, it is a scene, but the scene
   never costs someone the ability to finish the step.
2. **The hours are evidence, not a score.** Hackatime time exists to make a
   submission judgeable, not to rank people or to be gamed. Anything built on
   top of it inherits that burden of fairness.
3. **Promise nothing undecided.** The reward is not settled, so no surface may
   imply one. Flavour is allowed; claims are not.
4. **A phone is the first screen, not the fallback.** The primary user is a
   teenager who found this in a chat app.
5. **Reviewers are users too.** Throughput and fairness on the queue matter as
   much as wonder on onboarding, and the two are allowed to look different.

## Accessibility & Inclusion

**WCAG 2.2 AA is a hard bar**, auditable, not aspirational.

Already held and asserted by the test suite: `prefers-reduced-motion` honoured
for every animation and transition with every state it signalled left intact;
keyboard focus always visible, including inside `clip-path` chamfers where an
outline would be clipped away; no interaction hover- or pointer-only; no
horizontal overflow at 390×844 and primary actions reachable there.

**Contrast: measured, and it passes.** Every one of the thirty palette tokens
was checked against all eight grounds it can land on. Nothing used as text
falls under AA:

| Pairing | Ratio | |
|---|---|---|
| `parchment-100` on `night-900` | 14.1:1 | AAA |
| `parchment-300` on `night-900` | 10.1:1 | AAA |
| `parchment-500` on `night-900` | 5.8:1 | AA |
| `parchment-500` on `night-800`, the panel face | **5.0:1** | AA, and the thinnest margin in the palette |
| `brass-600` on `night-900` | 7.0:1 | AAA |

The tokens that *do* fail (`ember-500` at 2.8:1, `night-500`, `arcane-500`)
are only ever backgrounds or borders, never text, and each clears the 3:1 that
1.4.11 asks of a non-text boundary. The suspicion that muted parchment and the
brass accents were the likely failures turned out to be wrong in both cases.

**The one thing to watch:** `parchment-500` on `night-800` is 5.04:1. If the
panel face ever lightens toward `night-700` that pairing drops to 4.19:1 and
fails. The margin is the reason `--color-night-800` is not a free choice.

**Known gaps that remain:** the drawer and the HUD are the only modal surfaces
and both now seal the page behind them, but nothing enforces that for a third
one added later. And `greengoth.woff2` is still uncommitted, so the display
face falls back to a serif stack. That is deliberate and documented in
`app/assets/fonts/README.md`, but it means nobody has seen the intended
titles.
