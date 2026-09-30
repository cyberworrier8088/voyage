# Voyage

A Hack Club YSWS ("You Ship, We Ship") platform. A participant builds and
ships a project, writes devlogs against their Hackatime hours, a reviewer
approves the work and pays out coins, and the coins spend in a shop.

Rails 8, Hotwire (Turbo + Stimulus), ViewComponent, Tailwind CSS, PostgreSQL,
Minitest with Capybara for system tests.

## Local setup

```bash
podman compose -f compose.dev.yml up -d   # or docker compose; postgres on :5432
cp .env.example .env   # fill in what you need, see Environment below
bin/setup               # gems, database, then starts the server on :3000
bin/rails db:seed       # optional demo data, in another shell
```

`bin/setup` ends by exec'ing `bin/dev` (`Procfile.dev`: Rails server plus the
Tailwind watcher; pass `--skip-server` to stop before that). Browse on the
exact `APP_URL` origin: `localhost` and `127.0.0.1` are separate cookie jars,
and OAuth only returns to the registered one.

To become the first admin, sign in once, then either promote yourself...

```bash
bin/rails runner 'User.find_by(email: "you@example.com").update!(role: :super_admin)'
```

...or put your `hca_id` (`ident!abc123`) in `BOOTSTRAP_ADMIN_HCA_IDS` and sign
in again.

## Environment

`.env` is gitignored and loaded in development and test only; production uses
real environment variables. Anything marked *credential* is read from
`bin/rails credentials:edit` first and the environment variable second.

| Variable | Meaning |
|---|---|
| `APP_URL` | Origin the app is reached on. Builds every OAuth redirect URI; production checks `Host` against it. |
| `DATABASE_URL` | Production only; overrides the compose `db` service built from `POSTGRES_*`. |
| `HACKCLUB_CLIENT_ID` / `_SECRET`, `HACKCLUB_AUTH_URL` | Hack Club Auth OAuth app credentials and issuer (defaults to production). |
| `HACKCLUB_SCOPES` | Extra OIDC scopes, added to `openid email verification_status`. Only after the app is registered for them. |
| `HACKATIME_CLIENT_ID` / `_SECRET`, `HACKATIME_URL` | Hackatime OAuth app credentials (mark it confidential) and base URL. |
| `LAPSE_CLIENT_ID` / `_SECRET`, `LAPSE_API_URL`, `LAPSE_URL` | Lapse OAuth app credentials (register at lapse.hackclub.com/developer/apps with the callback `APP_URL/auth/lapse/callback`), the API base and the site the links point at. Without them the connect buttons say Lapse is not configured. |
| `SLACK_BOT_TOKEN` | *credential.* Bot token for DMs and profile lookup. `SLACK_DISABLED=1` runs without one. |
| `AIRTABLE_PAT`, `AIRTABLE_BASE_ID` | *credential (PAT).* One token and base for the participant/shop-transactions export. |
| `AIRTABLE_YSWS_BASE_ID` | The programme's separate YSWS submission base. |
| `AIRTABLE_USERS_TABLE` / `_TRANSACTIONS_TABLE` / `_YSWS_TABLE` / `_FIELD_PREFIX` | Table/column naming overrides. |
| `FRAUD_API_KEY`, `FRAUD_EVENT_ID` | *credential (key).* Joe (the integrity check) API key, scoped to one programme; also the default webhook token. |
| `FRAUD_WEBHOOK_TOKEN`, `FRAUD_WEBHOOK_DISABLED` | Overrides the inbound webhook secret, or closes that route instead of leaving it open. |
| `BOOTSTRAP_ADMIN_HCA_IDS` / `_EMAILS` | Identities promoted to super admin on first sign-in. |
| `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY` / `_DETERMINISTIC_KEY` / `_KEY_DERIVATION_SALT` | *credential (`active_record_encryption`).* Keys for the Hackatime tokens stored encrypted. Development and test derive stand-ins when neither source has them; every other environment refuses to boot without all three. |
| `APP_HOSTS`, `CANONICAL_HOST_REDIRECT` | Extra hostnames this deployment answers on; redirect mismatched origins (proxy-only). |
| `TRUSTED_PROXIES` | IPs/CIDRs allowed to set `X-Forwarded-For`; the rate limiter keys on the result. |
| `TELESCREEN_URL`, `UNIFIED_DB_URL_PREFIX` | Where an admin reads raw time tracking, and how an Airtable record id becomes a link. |
| `MAGICK_BIN` | ImageMagick binary name/path, for the share-card PNG. |
| `POSTGRES_HOST/_PORT/_USER/_PASSWORD` | Development/test: `compose.dev.yml` already matches the defaults. Production: `POSTGRES_PASSWORD` is required on both `web` and `db` in `compose.yml`. |
| `CSP_REPORT_ONLY` | Reports Content-Security-Policy violations instead of blocking them. |

`SLACK_API_URL`, `AIRTABLE_API_URL` and `FRAUD_API_URL` override each
provider's base URL; only the test suite uses them, to point at a stub.

## Tests

```bash
bin/ci                    # rubocop, brakeman, gem/importmap audits, tests, seeds
bin/rails test             # unit and integration
bin/rails test:system      # headless Firefox; not in bin/ci
```

Nothing in the suite reaches Hack Club Auth, Hackatime, Slack, Airtable or Joe:
outbound HTTP is stubbed with WebMock, credentials forced blank in test.

## Production checklist

- Set `APP_URL`, the Slack token (or `SLACK_DISABLED=1`) and a fraud webhook
  token (or `FRAUD_WEBHOOK_DISABLED=1`); all three fail loudly at boot rather
  than silently at runtime.
- Move attachments off `config.active_storage.service = :local` and jobs off
  the in-process `:async` adapter; neither survives a redeploy otherwise.
- Set `TRUSTED_PROXIES` to exactly the proxies in front of the app, or the
  rate limiter's IP buckets are wrong in either direction.
- `compose.yml` is the production stack: `web`, `db` (Postgres) and `redis`
  (Action Cable for the shared map cursors). Development runs cable in-process.
- Nothing schedules `AirtableSyncJob` or `StreakSweepJob`; put both on a cron
  (half-hourly and daily are the intended cadences). Circuits need no cron:
  weeks open, refresh and close on page reads, and settle from the approval hooks.

## More

- [PRODUCT.md](PRODUCT.md): what the product is and who it's for.
- [docs/design-notes.md](docs/design-notes.md): architecture, domain flows, the design system.
- [docs/integrations.md](docs/integrations.md): every external service, what it's used for.
- [docs/product/README.md](docs/product/README.md): per-feature product notes.
- [config/scenes/README.md](config/scenes/README.md): writing a dialogue scene.
