ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"

# The suite wipes whatever database it connects to, so refuse to run unless
# that database is clearly a test one.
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

WebMock.disable_net_connect!(allow_localhost: true)

OmniAuth.config.test_mode = true

Dialogue.paths << Rails.root.join("test/fixtures/scenes")

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    setup do
      OmniAuth.config.mock_auth.clear
      Setting.delete_all
      ActiveStorage::Current.url_options = { host: "example.com" }

      # Rate limits are keyed by IP; every test shares one IP, so clear between tests.
      Rails.application.config.rate_limit_store.clear

      # Quiet Hackatime by default; a test needing specific data stubs its own
      # (later stubs win in WebMock).
      stub_hackatime_projects([])
      stub_hackatime_hours(0)
      stub_hackatime_ai_seconds(0)
    end

    teardown do
      OmniAuth.config.mock_auth.clear
    end

    # --- Builders --------------------------------------------------------
    # Plain factories, not fixtures: hca_id and file attachments are awkward in YAML.

    # An established participant (signed in, character built) — what most
    # tests mean by "a user". A new account is `create_newcomer`.
    def create_user(admin: false, **attrs)
      User.create!({
        hca_id: "ident!#{SecureRandom.hex(6)}",
        email: "maker-#{SecureRandom.hex(3)}@example.com",
        name: "Maker",
        role: admin ? :admin : :participant,
        onboarding_step: :done,
        # Verified with the provider, so `can_ship?` passes; a test about the
        # verification gate itself sets ysws_eligible: false.
        ysws_eligible: true,
        # Already past both walkthroughs; a test about one clears it explicitly.
        tour_seen_at: Time.current,
        devlog_tour_seen_at: Time.current
      }.merge(attrs))
    end

    # Fresh signup: no character, gated out of the app until they build one.
    def create_newcomer(**attrs)
      create_user(onboarding_step: :character, tour_seen_at: nil, **attrs)
    end

    def create_reviewer(**attrs) = create_user(role: :reviewer, **attrs)

    # Every sidebar link unlocked, including /leaderboard (see
    # ApplicationHelper::LOCKS). Use plain create_user to test the lock itself.
    def create_veteran(**attrs)
      user = create_user(**attrs)
      LedgerEntry.grant!(user: user, kind: :shipped)
      LedgerEntry.grant!(user: user, kind: :approved)
      user
    end

    # Shipped via the real `ship!` call, not a raw status write, so the paper
    # trail includes a real ship entry.
    def create_shipped_project(user: nil, actor: nil, **attrs)
      project = create_project(user: user, **attrs)
      project.ship!(actor: actor || project.user)
      project.reload
    end

    # Tops up tracked time first so the devlog clears the hours gate for real.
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
      # URLs and tags default present since shipping requires them; pass
      # repo_url: "" or project_type: nil to omit.
      project = Project.new({ title: "A Thing", description: "It does things.",
                              repo_url: "https://github.com/maker/a-thing",
                              demo_url: "https://a-thing.example",
                              project_type: :software, platforms: %w[web] }.merge(attrs))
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

    def create_published_campaign(region_id: 1, title: "The Kiverian Road", **attrs)
      campaign = Campaign.create!({ region_id: region_id, title: title,
                                    description: "A road with steps.",
                                    badge_name: "Roadwalker", badge_glyph: "⚑",
                                    gem_reward: 2 }.merge(attrs))
      campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project")
      campaign.steps.create!(position: 2, kind: :ship_project, descriptor: "Ship another")
      item = ShopItem.create!(name: "Road patch", status: :hidden)
      item.image.attach(screenshot_upload)
      item.save!
      campaign.update!(reward_item: item)
      campaign.publish!
      campaign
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

    # Matches any account/project unless a later stub narrows it.
    def stub_hackatime_ai_seconds(seconds, account: nil)
      path = %r{/api/v1/users/#{account || '[^/]+'}/stats}

      stub_request(:get, %r{\A#{Regexp.escape(Rails.application.config.hackatime.base_url)}#{path}})
        .with(query: hash_including({}))
        .to_return(status: 200, body: { total_seconds: seconds }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    def slack_url(method) = "#{Rails.application.config.slack.base_url}/#{method}"

    # Slack answers 200 with `ok: false` on failure, so status defaults to 200
    # even for a refusal; pass body as a hash, or inline as keywords.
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

    # Unlike stub_slack, Airtable failures use a real error status code.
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

    # Config is blank in test by default, so nothing reaches the fraud service
    # unless a test opts in via this block.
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

    def with_airtable(pat: "pat-test", base_id: "appTest")
      was = [ Rails.application.config.airtable.pat, Rails.application.config.airtable.base_id ]
      Rails.application.config.airtable.pat = pat
      Rails.application.config.airtable.base_id = base_id
      yield
    ensure
      Rails.application.config.airtable.pat, Rails.application.config.airtable.base_id = was
    end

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
    # Drives the real OmniAuth callback rather than poking the session directly.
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
