# Voyage (v2)

Rails 8.1 app for Hack Club: members sign in with Hack Club Auth, create a character, submit projects, reviewers approve them, shipped work earns coins for the shop. The RPG flavor (the lord's letter, the map, character creation) lives in the UI copy only — code stays plain technical English.

## Environment

- The dev server on localhost:3000 is run by the user. Never start `bin/dev` or `rails s` yourself. When a change looks "missing" or an old error persists, first check the server is running and fresh (`lsof -i :3000`) — stale-server has been misdiagnosed as broken code before. Ask the user to restart; don't restart for them.
- Auth is Hack Club Auth (OIDC). Dev uses the real `auth.hackclub.com`, not a local stub.
- `.env` is gitignored and holds real credentials. Never read, print, or invent values. New config: add a placeholder line and tell the user to fill it in.
- Tailwind v4: layer order is `theme < base < components < utilities`, and unlayered CSS beats every layer. Check which layer you are in before fighting specificity.
- Tests: run the suite when a change touches logic, but only against the local test database. Never run tests, seeds, or destructive tasks against the dev database — it has real users in it. If a task would touch a non-test database, stop and ask.
- `db:create`, `db:schema:load`, `db:drop`, `db:reset`, `db:setup`, `db:purge` and `db:truncate_all` act on every database for the current env, which in development includes `voyage_development`. `TEST_DATABASE_URL` alone does not scope them. Always prefix with `RAILS_ENV=test`, and never pipe a db task's output through grep or tail. `development` is in `protected_environments`, so the task raises if you forget.

## Testing rules

- Never write unit tests after you write code.
- Highly prefer E2E tests (test/integration and test/system here) as the sole testing mechanism. Use them to verify complex features work. At the end of E2E tests, produce a verifiable and repeatable artifact (a screenshot under tmp/screenshots or a saved response body).
- If you must test a system in isolation, first write down all the ways it could fail, then write the code.

## Working rules

- Every patch, small fixes included, goes on a branch and is opened as a pull request (`gh pr create`) in the same turn the work is done. Don't merge into main locally or push to main.
- Before every commit, run `git rev-parse --abbrev-ref HEAD` and confirm the branch out loud. Session metadata has lied before; a 49-file commit once landed on the wrong branch.
- Commits: conventional commits. A description, if needed, is a short list of sub-changes, each also in conventional form. No paragraphs. Getting this wrong has cost whole-branch history rewrites.
- Comments: almost none. Only for a constraint the code can't show. Never narrate what a CSS rule does or why an edit is correct.
- Vocabulary: plain technical names for everything — identifiers, comments, commit messages, chat descriptions of code. No coined or metaphorical terms ("fence", "armiger", "admin door"). If a Rails developer wouldn't recognize the word, don't use it.
- UI changes: before handing off, render the page yourself (`firefox --headless --screenshot /tmp/shot.png http://localhost:3000/...`) and Read the screenshot. If the page needs a signed-in session, verify what you can and say exactly what you could not see.
- After any multi-file change, re-review the full diff as a senior engineer — edge cases, data-loss paths, redundant code and comments — before saying it's done. Assume this instruction every time; it should never need to be typed.
