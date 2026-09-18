---
name: friendly-ui
description: Audit and fix how a page talks to the person using it: empty states that lead somewhere, errors that say how to recover, labels that survive typing, feedback that arrives, and destructive actions that can be taken back. Use when asked to make a page, flow or the whole app friendlier, warmer or less confusing, or to review UX copy and states.
---

# Friendly UI

A page is friendly when someone who has never seen it knows what it is for,
what to do next, and that nothing they do is unrecoverable. This skill is the
checklist for that, plus the procedure for applying it to a whole app.

**Friendly is fewer words, not more.** A good interface does not need a
sentence explaining it, because the layout, the title and the controls
already say it. Every line you add is a line someone has to read to find out
they did not need it. Before writing any copy, ask what it tells a person
that the screen does not. If the answer is nothing, delete it. This is the
rule this skill breaks most often, so check it first and check it last.

Voice for this codebase is set by `PRODUCT.md`: second person, plain and warm,
short sentences, empty states admit emptiness. Friendly does not mean jokey.
It means respectful and clear.

## The seven checks

Run every surface against these. Each one names the defect, then the fix.

### 1. Empty states lead somewhere

An empty screen answers one question: what do I do now. Usually a title is
the whole answer, because the page around it already says what lives here.

- **Defect:** a title so vague it could sit on any page. "No data",
  "Nothing here".
- **Fix:** a title that names what is missing, on this page, in as few words
  as carry it. "The queue is clear". "Nothing matches these filters".
- **Add an action only when it saves a trip** the person would otherwise
  make through the nav. Never add one that duplicates a button already on
  screen.
- **Add a sentence only when the reason is not guessable.** "Orders arrive
  as people spend coins" under a title on an Orders page is noise. "We have
  not decided what the boards measure" is not, because nothing else on the
  page says the feature is unfinished rather than broken.
- Never leave a bordered panel sized to the viewport around a one-line
  message. The box should fit the words.

### 2. Errors name the fix, not the fault

- **Defect:** blame ("You entered an invalid URL"), bare state ("Invalid"),
  or a rule with no remedy ("Body can't be blank").
- **Fix:** say what to do. "Enter a link that starts with http." Name the
  field, describe the problem, give the remedy. Never make the person feel
  at fault for a rule they could not have known.
- Errors belong beside the field, tied with `aria-describedby`, not only in
  a banner at the top.
- Validate on blur, not on every keystroke.

### 3. Labels survive typing

- **Defect:** a placeholder standing in for a label. It vanishes on the
  first keystroke and screen readers treat it inconsistently.
- **Fix:** every control has a real `<label>`, visible where there is room,
  `sr-only` only when the surrounding text already names it. Placeholders
  show an example, never the name of the field.
- Required is marked visibly and programmatically, and said before the
  person starts typing, not after they submit.

### 4. Something answers within a moment

- **Defect:** a control that does nothing visible while it works, so the
  person presses it again.
- **Fix:** an immediate state change on press. Under a second, no loader.
  One to three seconds, an inline spinner with a word. Longer, a skeleton
  that keeps the page's shape so it does not jump.
- Content arriving in a frame the person cannot see needs `aria-live` so it
  is announced.

### 5. Nothing is a one-way door

- **Defect:** a destructive action with no confirmation and no way back.
- **Fix:** confirm it, or offer undo inside a safe window. Confirmation
  should say what will be lost, in the person's words, not "Are you sure?".
  Reserve the danger colour for the action that destroys.

### 6. The next step is obvious

- **Defect:** several equal-weight controls, or a page that ends without
  saying what happens now.
- **Fix:** one primary action per view, everything else quieter. After a
  thing is done, say what happens next and who does it.
- Do not explain in helper text what a good label already says. Helper text
  under every field is noise; keep it for a rule that cannot be inferred.

### 7. It works at 375 pixels and by keyboard

- Every target at least 44 by 44 pixels **as drawn**, not only as a hit area.
- No sideways scroll, no control pushed under a fixed element.
- Visible focus ring on everything focusable, in the same style throughout.
- Every hover effect has a focus partner.

## Procedure

1. **Enumerate the surfaces.** Prefer the repo's own page list over guessing
   (`test/page_walk.rb` here). Include the states a walk misses: empty,
   error, loading, permission-denied, and the first-run view.
2. **Capture, do not imagine.** Screenshot each surface at a phone and a
   desktop width and read the images. A rule checked in your head is not
   checked. Re-capture after each fix and look again.
3. **Grep for the classes of defect** rather than reading every file:
   empty-state strings, `placeholder:` without a nearby `label`, validation
   messages, `method: :delete` without a confirm.
4. **Fix the cause at the narrowest level.** A shared component beats the
   same edit in nine views.
5. **Keep the voice.** Match the surrounding copy. Do not add exclamation
   marks, jokes or emoji to make something "friendly"; make it clearer.
6. **Verify.** Run the app's own accessibility and mobile suites, not just
   the unit tests, and re-read the screenshots.

## What not to do

- Do not add helper text everywhere. More words is not more friendly.
- Do not write a sentence that restates the title, the panel heading or the
  page name. "Nothing shipped / They have not sent anything to a reviewer
  yet" is one thought written twice.
- Do not explain what a thing is to the people whose job is that thing. An
  admin on the campaigns page knows what a campaign is.
- Do not soften an error until it stops saying what to do.
- Do not invent a next action where none exists; say who acts and when.
- Do not restyle for its own sake. This skill changes what a page says and
  whether it can be recovered from, not its visual world.
