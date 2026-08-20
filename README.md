# Voyage

A Hack Club YSWS platform: participants ship projects, write devlogs against
Hackatime time tracking, and reviewers approve hours and pay out coins.
Rails 8, Hotwire, ViewComponent, Tailwind.

- **Design notes** — [docs/design-notes.md](docs/design-notes.md)
- **Airtable export** — [docs/airtable.md](docs/airtable.md)

## Local development

PostgreSQL, the same as production. `compose.yml` runs one with the credentials
`config/database.yml` already defaults to, so nothing needs setting in `.env`
to get a database.

```bash
podman compose up -d   # or docker compose — postgres on :5432
cp .env.example .env   # fill it in — see Environment
bin/setup              # gems, database, then starts the server on :3000
bin/rails db:seed      # optional demo data, in another shell
```

Point `POSTGRES_HOST`, `_PORT`, `_USER` or `_PASSWORD` at your own server
instead if you already run one. On rootless podman, `podman compose` shells out
to the docker plugin and needs the socket up first:
`systemctl --user enable --now podman.socket`.

`bin/setup` ends by exec'ing `bin/dev`, which runs the server and the Tailwind
watcher together. Pass `--skip-server` to stop before that.
`app/assets/builds/tailwind.css` is generated, not committed — if styles look
missing outside `bin/dev`, run `bin/rails tailwindcss:build`.

Browse on the exact `APP_URL` origin. `localhost` and `127.0.0.1` are separate
cookie jars, and OAuth only returns to the registered one.

### Becoming the first super admin

Roles are handed out by super admins, so the first one is bootstrapped from the
environment. Sign in once, find yourself, then promote:

```bash
bin/rails runner 'puts User.pluck(:hca_id, :name, :email)'
bin/rails runner 'User.find_by(name: "You").update!(role: :super_admin)'
```

Or put your `hca_id` (`ident!abc123`) in `BOOTSTRAP_ADMIN_HCA_IDS` and sign in
again — the promotion happens on account *creation*, so it needs a second pass.

## Production

PostgreSQL, reached through `DATABASE_URL` — which is the only difference from
development, so nothing arrives here having only ever run on another adapter.

```bash
bundle install
RAILS_ENV=production bin/rails db:prepare assets:precompile
RAILS_ENV=production bin/rails server
```

Three things fail loudly at boot rather than silently at runtime: a missing
`APP_URL`, a missing Slack token, and a missing fraud webhook token. Each names
its escape hatch in the error. The last one matters most — the webhook route is
the only one an unauthenticated caller can reach, and an `approved` outcome on
it releases a reward.

Two things still need attention on a real deployment:

- **Attachments** are on `config.active_storage.service = :local`, so
  screenshots want a persistent volume. Moving the database to Postgres does not
  move them.
- **Jobs** run on the default in-process `:async` adapter, so anything queued is
  lost on restart.

## Environment

`.env` is gitignored and loaded in development and test only. In production,
set real environment variables. Secrets marked *credentials* are read from
`bin/rails credentials:edit` first and the environment second, so a host that
injects secrets does not also need `config/master.key`.

### Required

| Variable | What it is |
|---|---|
| `APP_URL` | The origin this app is reached on, scheme included, no trailing slash. Every OAuth `redirect_uri` is built from it and production checks the `Host` header against it. |
| `DATABASE_URL` | Production only. The PostgreSQL connection string. |
| `HACKCLUB_CLIENT_ID` / `_SECRET` | <https://auth.hackclub.com/developer_apps>. Redirect URI `{APP_URL}/auth/hack_club/callback`. |
| `HACKATIME_CLIENT_ID` / `_SECRET` | <https://hackatime.hackclub.com/oauth/applications>. Mark it confidential. Redirect URI `{APP_URL}/auth/hackatime/callback`. |
| `SLACK_BOT_TOKEN` | *credentials: `slack.bot_token`.* Outbound DMs and handle lookup. Set `SLACK_DISABLED=1` to run without it on purpose. |
| `FRAUD_API_KEY` | *credentials: `fraud.api_key`.* Joe, the integrity check. Doubles as the inbound webhook token. Set `FRAUD_WEBHOOK_DISABLED=1` to close the route instead. |

### Optional

| Variable | Default |
|---|---|
| `BOOTSTRAP_ADMIN_HCA_IDS` | Comma-separated `sub` claims promoted to super admin on first sign-in. Prefer this over the email list — the `sub` claim always arrives, the email claim may not. |
| `BOOTSTRAP_ADMIN_EMAILS` | Same, matched on email. |
| `HACKCLUB_AUTH_URL` | `https://auth.hackclub.com` in production, the staging instance elsewhere. |
| `HACKCLUB_SCOPES` | Extra OIDC scopes, space separated, *added* to `openid email verification_status`. Only set this after registering them — one unregistered scope makes the provider refuse every sign-in. |
| `APP_HOSTS` | Extra host names this deployment answers on. |
| `CANONICAL_HOST_REDIRECT` | `true` in development. Only turn it on elsewhere behind a proxy that forwards the dialled host, or it loops. |
| `AIRTABLE_PAT`, `_BASE_ID`, `_YSWS_BASE_ID` | *credentials: `airtable.pat`.* The export is skipped entirely when unset. `bin/rails airtable:setup` creates the tables. |
| `AIRTABLE_USERS_TABLE`, `_TRANSACTIONS_TABLE`, `_YSWS_TABLE`, `_FIELD_PREFIX` | `Users`, `Transactions`, `YSWS Project Submission`, `Loops`. |
| `FRAUD_EVENT_ID` | `boot-ysws`. Scopes every call to one programme. |
| `FRAUD_WEBHOOK_TOKEN` | Falls back to `FRAUD_API_KEY`. Only set it to use a different secret inbound than outbound. |
| `HACKATIME_URL`, `SLACK_API_URL`, `AIRTABLE_API_URL`, `FRAUD_API_URL`, `TELESCREEN_URL` | The real services. Override to point at a stub. |
| `POSTGRES_HOST`, `_PORT`, `_USER`, `_PASSWORD` | `localhost`, `5432`, `voyage`, `voyage` — matching `compose.yml`. Development and test only; production uses `DATABASE_URL`. |
| `RAILS_MAX_THREADS`, `WEB_CONCURRENCY`, `RAILS_LOG_LEVEL`, `PORT` | `5`, Puma's default, `info`, `3000`. |
| `CSP_REPORT_ONLY` | Unset. Set it to watch violations without blocking. |

Active Record encryption keys live in encrypted credentials. Keep
`config/master.key` out of the repo.

## Roles

`User#role`, each a superset of the one before.

| Role | Can |
|---|---|
| `participant` | Ship their own submissions. The default. |
| `reviewer` | That, plus the review panel at `/review`. |
| `admin` | That, plus the whole admin area: users, settings, any submission. |
| `super_admin` | That, plus handing out roles. |

Gates are asked as capabilities — `User#admin?` covers admin and super admin,
`User#can_review?` covers reviewer and up. The enum is declared with
`prefix: :role` so it does not generate an exact-match `admin?` that would lock
super admins out.

The last remaining super admin cannot be demoted, by themselves or anyone else.

## Tests

```bash
bin/ci                    # rubocop, brakeman, gem and importmap audits, tests, seeds
bin/rails test            # unit and integration
bin/rails test:system     # not in bin/ci; needs Chrome
```

Nothing in the suite reaches Hack Club Auth, Hackatime, Slack, Airtable or Joe:
outbound HTTP is stubbed with WebMock, and the Slack, Airtable and fraud
credentials are forced blank in test so a token in someone's `.env` cannot
change the result.
