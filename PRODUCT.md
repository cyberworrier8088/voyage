# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

**Primary: teenage makers in Hack Club.** They arrive from a Hack Club channel
or a friend, sign in with a Hack Club Auth account they already have, and want
something they built to count. Many are on a phone, and many are new to the
idea that finishing a project is worth anything; they might bounce if the
first screen looks like a form.

**Reviewers** read the queue, a submission plus the hours behind it, decide
approve or send back with a reason, and work through many in a sitting, so
throughput matters more than delight.

**Admins and super admins** run the round: lock/unlock submissions, set the
start date, publish announcements, promote reviewers, fix records. `super_admin`
exists so "admin" can be granted without the ability to change roles.
**Fulfillers** see the queue of paid shop orders and mark them fulfilled,
without the rest of the admin area.

## Product Purpose

Voyage is a Hack Club **YSWS** ("You Ship, We Ship") program: a teenager
builds and publishes a qualifying project, submits it here with the Hackatime
projects the hours came from, a reviewer approves it, and Hack Club ships
something back. This runs as a real program with real participants and a real
round, not a prototype: success is a participant finishing something they'd
otherwise have abandoned, and a reviewer judging it fairly and quickly.

## Positioning

Every YSWS platform is a form with a review queue behind it. Voyage's
difference is that **the program is played rather than filled in.** The
premise is diegetic: Cecil has written asking for
people who can build, and the app is the world that letter came from. Signing
up is a character sheet, onboarding is a visual-novel scene scripted in YAML
rather than a wizard, and the home screen is a map with your business hung
around its edge, a claim that a neighbouring program could not copy without
committing to the same world.

## Operating Context

- **Identity is centralized** via Hack Club Auth (OIDC); the `sub` claim is
  identity, email is not, because email can change. **Hackatime is the
  evidence**, and optional to connect: a separate OAuth handshake on an
  existing session that never creates or identifies a user.
- **Hours must fall inside the program window**: only time logged after a
  start date counts, per-participant with a program-wide default. **Rounds
  open and close** behind an explicit lock so late edits can't land.
- **Reviewing is a queue**, longest wait first, so a resubmission goes to the
  back rather than the position it held before being sent back.

See [docs/integrations.md](docs/integrations.md) for identity and Hackatime,
and [docs/design-notes.md](docs/design-notes.md) for the rest of the model.

## Capabilities and Constraints

**Confirmed and built:** Hack Club Auth sign-in with optional Hackatime;
two-step gated onboarding as visual-novel scenes; a walkthrough through the
first submission; submissions moving draft → submitted → approved/rejected
with resubmission; a paper trail of every ship, comment, verdict and edit; a
reviewer queue and admin area; coins, gems, rank, badges and streaks on a
ledger at `/coins`; a shop spending coins and gems, with fulfilment for the
orders it takes.

**Intended, not yet built:** the leaderboard shows a participant their own
records rather than ranking people, what it would rank on, and who could
appear, isn't settled.

**Explicitly undecided, not to be invented:** what a participant receives
beyond what the shop currently offers ("rare and exotic prizes" is flavour,
never a claim); what the leaderboard ranks on; round dates, deadlines and
eligibility beyond `ysws_eligible` / `verification_status` from Hack Club
Auth. **Constraints on future work:** Rails with Hotwire and importmap, no
bundled JS dependencies, no external asset hosts. A claim that doesn't arrive
from a provider leaves its column null and nothing breaks.

## Brand Commitments

The program is **Voyage**, tagline **"Build. Battle. Repeat."** Every
user-visible name lives in `config/initializers/branding.rb` (`Keep::`), so
renaming the site is a change to that file, not a grep. The world is fixed:
**Cecil**, and Annie at the shop counter, but the
voice talking to you is plain and warm: second person, no hype, the setting
stays in names and captions rather than in how anything is explained. An empty
state admits nothing has landed there yet, error copy says the true thing
first. Committed assets in `public/` are the wordmark, the og card and the
map; type is **Fredoka** for copy, **National Park** for UI chrome and
**Balsamiq Sans** for headings, self-hosted from `app/assets/fonts/`.

**Absences future work must not fabricate:** no participants yet, no
submissions, no testimonials, no press, no usage numbers, no named partner or
sponsor. Nothing may claim a past round happened.

## Product Principles

1. **Played, not filled in.** Ceremony is the product. Where a step could be a
   form or a scene, it is a scene, but never at the cost of finishing it.
2. **The hours are evidence, not a score.** They make a submission judgeable,
   not a ranking to be gamed.
3. **Promise nothing undecided.** The reward isn't fully settled, so no
   surface may imply more than what's actually offered.
4. **A phone is the first screen, not the fallback.**
5. **Reviewers are users too.** Throughput and fairness matter as much as
   wonder on onboarding, and the two can look different.

## Accessibility & Inclusion

**WCAG 2.2 AA is a hard bar**, auditable, not aspirational: reduced motion is
honoured for every animation with every state it signalled left intact;
keyboard focus is always visible, the same ring on every key, plate, chip and
field; no interaction is hover- or pointer-only; nothing overflows at
390×844, and primary actions are reachable there. The palette is checked for
contrast against every ground it lands on; see
[docs/design-notes.md](docs/design-notes.md) for the token set.
