ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"

# The suite drops and rebuilds the database it runs against, so it refuses to
# run against anything not named like a test database. This is the seatbelt
# behind the `url:` pin in database.yml: a future config change, a stray
# TEST_DATABASE_URL or a new environment cannot quietly point the suite at
# development or production again.
config = ActiveRecord::Base.connection_db_config
unless config.configuration_hash[:database].to_s.end_with?("_test")
  abort <<~MESSAGE
    Refusing to run the test suite against #{config.env_name.inspect} database
    #{config.configuration_hash[:database].inspect}. The suite wipes the
    database it connects to. Check DATABASE_URL / TEST_DATABASE_URL and
    config/database.yml.
  MESSAGE
end

require "rails/test_help"
require "webmock/minitest"

# Nothing in the suite may touch Hack Club Auth or Hackatime for real.
WebMock.disable_net_connect!(allow_localhost: true)

OmniAuth.config.test_mode = true

# Scenarios the suite writes for itself, alongside the ones the app ships with.
Dialogue.paths << Rails.root.join("test/fixtures/scenes")

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    setup do
      OmniAuth.config.mock_auth.clear
      Setting.delete_all
      ActiveStorage::Current.url_options = { host: "example.com" }

      # Rate limit counters are keyed by IP, and every test comes from the same
      # one, so without this the fiftieth sign-in of the suite is throttled by
      # the forty-nine before it.
      Rails.application.config.rate_limit_store.clear

      # A quiet Hackatime by default, so a test that merely happens to render
      # a page for a connected user does not have to care. Later stubs win in
      # WebMock, so a test that needs specific data just registers its own.
      stub_hackatime_projects([])
      stub_hackatime_hours(0)
      stub_hackatime_ai_seconds(0)
    end

    teardown do
      OmniAuth.config.mock_auth.clear
    end

    # --- Builders --------------------------------------------------------
    # Plain factory methods rather than fixtures: every record here has an
    # externally-issued id (hca_id) and a file attachment, both of which are
    # awkward to express in YAML.

    # `admin: true` is kept as a shorthand for `role: :admin` because most
    # callers only care about the one bit, and reads better than spelling the
    # role out at every call site that just needs someone with the run of the
    # place.
    # An established participant: signed in, character built, free to
    # use the app. That is what almost every test means by "a user", and it is
    # what the database mostly holds. A brand new account is the special case,
    # so it gets its own builder rather than a flag here.
    def create_user(admin: false, **attrs)
      User.create!({
        hca_id: "ident!#{SecureRandom.hex(6)}",
        email: "maker-#{SecureRandom.hex(3)}@example.com",
        name: "Maker",
        role: admin ? :admin : :participant,
        onboarding_step: :done,
        # Been here before, so /home does not open with the walkthrough over
        # it. A test about the walkthrough clears this, and `create_newcomer`
        # does not have it in the first place.
        tour_seen_at: Time.current,
        # The same, for the second walk: a submission's page does not open with
        # the devlog explanation over it unless a test asks for it.
        devlog_tour_seen_at: Time.current
      }.merge(attrs))
    end

    # Fresh out of the Hack Club Auth callback: no character, no
    # submissions, and gated out of the rest of the app until they have some.
    def create_newcomer(**attrs)
      create_user(onboarding_step: :character, tour_seen_at: nil, **attrs)
    end

    def create_reviewer(**attrs) = create_user(role: :reviewer, **attrs)

    # Somebody far enough along that every sidebar link is unlocked.
    #
    # Two of the three are locked until an act unlocks them (see
    # `ApplicationHelper::LOCKS`), so a test about where the sidebar *goes* has
    # to say which side of that lock it is on. Anything asserting on a link to
    # /inventory or /leaderboard wants this; anything asserting on the lock
    # itself wants a plain `create_user`.
    def create_veteran(**attrs)
      user = create_user(**attrs)
      LedgerEntry.grant!(user: user, kind: :shipped)
      LedgerEntry.grant!(user: user, kind: :approved)
      user
    end

    # A submission in the reviewers' queue: created, then shipped the way its
    # owner would ship it, so its paper trail starts with a real ship entry
    # rather than a status set behind the model's back.
    def create_shipped_project(user: nil, actor: nil, **attrs)
      project = create_project(user: user, **attrs)
      project.ship!(actor: actor || project.user)
      project.reload
    end

    # A devlog, with enough tracked time on the submission to open the slot it
    # needs. The gate is about hours, and every test that wants a devlog wants
    # one that got past it rather than one written by hand around it.
    def create_devlog(project, body: "Wired the ledger up to the coins page and fixed the streak count.",
                      **attrs)
      link = project.hackatime_links.first ||
             project.hackatime_links.create!(hackatime_project_name: "thing")
      wanted = Devlog::PROJECT_MINIMUM_SECONDS +
               (Devlog.interval_seconds * (project.devlogs.count + 1))
      link.update!(counted_seconds: [ link.counted_seconds, wanted ].max)
      project.reload
      project.user.reload
      Devlog.create!(project: project, body: body, **attrs)
    end

    def create_project(user: nil, hackatime_names: [], **attrs)
      # Both links by default, because `create_shipped_project` ships and shipping
      # needs them. A test about a submission without one passes `repo_url: ""`.
      project = Project.new({ title: "A Thing", description: "It does things.",
                              repo_url: "https://github.com/maker/a-thing",
                              demo_url: "https://a-thing.example" }.merge(attrs))
      project.user = user || create_user
      project.screenshot.attach(screenshot_upload)
      hackatime_names.each { |name| project.hackatime_links.build(hackatime_project_name: name) }
      project.bypass_submission_lock = true
      project.save!
      project
    end

    def screenshot_upload(filename: "screenshot.png", type: "image/png")
      Rack::Test::UploadedFile.new(file_fixture(filename), type)
    end

    def connected_user(**attrs)
      create_user(
        hackatime_user_id: "42",
        hackatime_access_token: "tok_#{SecureRandom.hex(4)}",
        hackatime_token_expires_at: 1.hour.from_now,
        **attrs
      )
    end

    # --- Stubs -----------------------------------------------------------

    def hackatime_url(path) = "#{Rails.application.config.hackatime.base_url}#{path}"

    def stub_hackatime_projects(projects, query: hash_including({}))
      stub_request(:get, hackatime_url("/api/v1/authenticated/projects"))
        .with(query: query)
        .to_return(status: 200, body: { projects: projects }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    def stub_hackatime_hours(total_seconds, query: hash_including({}))
      stub_request(:get, hackatime_url("/api/v1/authenticated/hours"))
        .with(query: query)
        .to_return(status: 200, body: { total_seconds: total_seconds }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    # The AI-coding seconds behind a project's hours: the stats endpoint
    # filtered to the AI categories, which answers a total and nothing else.
    # Answers for every account and project unless a later stub narrows it.
    def stub_hackatime_ai_seconds(seconds, account: nil)
      path = %r{/api/v1/users/#{account || '[^/]+'}/stats}

      stub_request(:get, %r{\A#{Regexp.escape(Rails.application.config.hackatime.base_url)}#{path}})
        .with(query: hash_including({}))
        .to_return(status: 200, body: { total_seconds: seconds }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    def slack_url(method) = "#{Rails.application.config.slack.base_url}/#{method}"

    # Slack answers 200 with `ok: false` for failures, so the status is a
    # separate argument from the outcome and defaults to 200 even for a refusal.
    # The envelope can be written inline as keywords (`ok: false, error: "..."`)
    # or passed as a hash when `status:` is also in play.
    def stub_slack(method, body = nil, status: 200, headers: {}, **envelope)
      stub_request(:any, slack_url(method))
        .with(query: hash_including({}))
        .to_return(status: status, body: (body || envelope).to_json,
                   headers: { "Content-Type" => "application/json" }.merge(headers))
    end

    def airtable_url(path) = "#{Rails.application.config.airtable.base_url}#{path}"

    def airtable_records_url(table = "Users")
      airtable_url("/v0/#{Rails.application.config.airtable.base_id}/#{table}")
    end

    # Airtable answers with a real status code, so unlike `stub_slack` a refusal
    # here is a refusing status and not a 200 carrying bad news.
    def stub_airtable(url, body = {}, status: 200, headers: {})
      stub_request(:any, url)
        .to_return(status: status, body: body.to_json,
                   headers: { "Content-Type" => "application/json" }.merge(headers))
    end

    def fraud_url(path) = "#{Rails.application.config.fraud.base_url}#{path}"

    def fraud_projects_url(event_id = Rails.application.config.fraud.event_id)
      fraud_url("/api/v1/ysws/events/#{event_id}/projects")
    end

    def stub_fraud_create(body = { "id" => "joe-1", "status" => "pending" }, status: 201)
      stub_request(:post, fraud_projects_url)
        .to_return(status: status, body: body.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    # A key, and optionally a webhook token, for the length of the block. The
    # config is blank in test by default, so nothing reaches Joe unless a test
    # asks for it.
    def with_fraud(api_key: "joe-key", webhook_token: nil, webhook_disabled: false)
      config = Rails.application.config.fraud
      was = [ config.api_key, config.webhook_token, config.webhook_disabled ]
      config.api_key = api_key
      config.webhook_token = webhook_token
      config.webhook_disabled = webhook_disabled
      yield
    ensure
      config.api_key, config.webhook_token, config.webhook_disabled = was
    end

    # A token and a base for the length of the block, the same shape as
    # `with_slack_token` and for the same reason.
    def with_airtable(pat: "pat-test", base_id: "appTest")
      was = [ Rails.application.config.airtable.pat, Rails.application.config.airtable.base_id ]
      Rails.application.config.airtable.pat = pat
      Rails.application.config.airtable.base_id = base_id
      yield
    ensure
      Rails.application.config.airtable.pat, Rails.application.config.airtable.base_id = was
    end

    # A token for the length of the block. `Client.new` reads the config at
    # call time, so this is enough to make the whole path live in a test.
    def with_slack_token(token = "xoxb-test")
      was = Rails.application.config.slack.token
      Rails.application.config.slack.token = token
      yield
    ensure
      Rails.application.config.slack.token = was
    end
  end
end

module ActionDispatch
  class IntegrationTest
    # Drives the real OmniAuth callback rather than poking the session, so the
    # sign-in path under test is the one users actually take.
    def sign_in_as(user, **claims)
      OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(
        uid: user.hca_id, email: user.email, name: user.name, **claims
      )
      get "/auth/hack_club/callback"
      follow_redirect! if response.redirect?
      user
    end

    def hack_club_auth_hash(uid:, email: nil, name: nil, **raw)
      OmniAuth::AuthHash.new(
        provider: "hack_club",
        uid: uid,
        info: { email: email, name: name },
        credentials: { token: "id_token" },
        extra: { raw_info: { "email" => email, "name" => name }.merge(raw.stringify_keys) }
      )
    end

    def hackatime_auth_hash(uid: "42", token: "ht_token", expires_at: 1.hour.from_now.to_i, **info)
      OmniAuth::AuthHash.new(
        provider: "hackatime",
        uid: uid,
        info: { email: "maker@example.com" }.merge(info),
        credentials: { token: token, expires_at: expires_at },
        extra: { raw_info: { "id" => uid } }
      )
    end
  end
end
