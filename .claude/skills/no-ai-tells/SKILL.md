---
name: no-ai-tells
description: Strip the habits that make writing read as machine-written, with a list drawn from Claude Opus 5's own output. Use when writing or editing any prose a person will read: UI copy, docs, commit messages, code comments, release notes, PR bodies, or a reply, and whenever asked to make text sound human or less like AI.
---

# No AI tells

Two rules cover most of it.

1. **Say it once.** A restatement, a summary of what you just said, or a
   closing flourish is the commonest tell. Assume a line is unnecessary
   until it proves otherwise.
2. **Write the sentence you would say out loud.** If you would not say it to
   someone standing next to you, rewrite it.

## Opus 5's own habits

These were found by reading real Opus 5 commit messages, not by guessing.
They are the ones to grep for.

| Habit | Example of the habit | Write instead |
|---|---|---|
| Fragment as a closer | "No panning." "Nobody else sees it." | Let the last sentence run its normal length. |
| "instead of" / "rather than" as the default contrast | "cards fill the row instead of locking to two columns" | State the new behaviour. Name the old one only when it is the news. |
| "gone" for removal | "Project comments, their table and route are gone" | "Removed project comments." Name the actor and the verb. |
| Cause and effect welded with ", so" | "The gem loads Active Record during require, so the keys move" | Two sentences, or lead with the effect. |
| Every sentence opening "The [thing]" | "The action row now reserves that lane" | Sometimes lead with the person or the action. |
| Semicolon splicing two loose thoughts | "Escape zooms out; the button does the same." | A full stop. |
| "now" marking every change | "It now clamps to two lines" | Present tense. Keep "now" for a real before and after. |
| A measurement as proof of work | "35px", "a 100 KB raster" in a one-line fix | Give the number only if the reader must check it. |
| Two changes joined by ", and" in a title | "the shop sizes to its stock, and doc cards fill the row" | One change per title. |
| Situation, then instruction | "Everything you have is with the reviewers. Start something new while you wait." | Cut the situation. "Start something new." |
| Padding a verb with a condition | "…when you're ready", "…while you wait", "…if you'd like" | Stop at the verb. |
| Quoting UI strings as the subject | '"Body can't be blank" becomes a sentence that…' | Fine occasionally. Not every label. |
| "load-bearing" | | Name what depends on it. |
| "worth stating plainly", "to be clear", "honestly", "full stop" | | Delete the preamble and state the thing. |
| "carries", "does the work", "holds" as metaphor | | Say what it does. |
| "isn't just X, it's Y" / "not X, but Y" | | One clause. Say what it is. |

Watch the rhythm too: flat claim, fragment, reversal, repeated down a
passage. Once is voice. Four times is a machine.

## The general list

Words that mark text as machine-written: delve, intricate, tapestry,
pivotal, underscore, landscape, foster, testament, enhance, crucial,
showcase, leverage, harness, unlock, realm, paradigm, seamless, robust,
elevate, vibrant, groundbreaking, additionally, moreover, furthermore.

Constructions:

- **Rule of three.** Three items where the content supports two or five.
  Count them, then use the real number.
- **Tailing participle.** "…, highlighting its importance", "…,
  underscoring the shift". Cut it or make it a sentence.
- **Puffed copula.** "serves as", "stands as" where "is" works.
- **Vague attribution.** "experts say", "studies show". Name who, or drop it.
- **Significance inflation.** "pivotal", "marks a shift", "a testament to".
- **Hedged everything.** "may potentially", "could arguably". Commit or cut.
- **Section summary** at the end of a section. Delete.
- **Offer to continue.** "Let me know if you would like…". Delete.
- **Em dash.** A comma, a full stop or brackets.

Formatting: title case on ordinary nouns, bold scattered mid-paragraph, a
bold lead-in on every paragraph, a rule between every section, a table for
two facts, an emoji as a bullet.

## Procedure

1. Write it.
2. Grep the draft for the table above:
   `grep -niE "load-bearing|worth stating|not just|isn't just|full stop|instead of|rather than|; |—| now |carries"`
3. Read it aloud. Every sentence that sounds odd spoken is a rewrite.
4. Delete every line that restates one above it.
5. Count em dashes, semicolons, bolded openers, three-item lists and
   sentence-final fragments. More than one of each per screen, cut back.
6. Check the last paragraph hardest. The summary, the offer and the
   flourish collect there.

## Do not overcorrect

- The defect is the pattern, not one instance. A fragment is fine; four are
  a tic.
- Do not add slang, filler or jokes to sound human. People write plainly.
- Keep the domain's words. Plain is not vague.
- Call things by their common name: sidebar, button, panel, card, form.
  Never an internal class name or a word invented in the conversation.
