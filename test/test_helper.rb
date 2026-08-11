ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"

# Nothing in the suite may touch Hack Club Auth or Hackatime for real.
WebMock.disable_net_connect!(allow_localhost: true)

OmniAuth.config.test_mode = true

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    setup do
      OmniAuth.config.mock_auth.clear
      Setting.delete_all
      ActiveStorage::Current.url_options = { host: "example.com" }

      # A quiet Hackatime by default, so a test that merely happens to render
      # a page for a connected user does not have to care. Later stubs win in
      # WebMock, so a test that needs specific data just registers its own.
      stub_hackatime_projects([])
      stub_hackatime_hours(0)
    end

    teardown do
      OmniAuth.config.mock_auth.clear
    end

    # --- Builders --------------------------------------------------------
    # Plain factory methods rather than fixtures: every record here has an
    # externally-issued id (hca_id) and a file attachment, both of which are
    # awkward to express in YAML.

    def create_user(admin: false, **attrs)
      User.create!({
        hca_id: "ident!#{SecureRandom.hex(6)}",
        email: "maker-#{SecureRandom.hex(3)}@example.com",
        name: "Maker",
        admin: admin
      }.merge(attrs))
    end

    def create_project(user: nil, hackatime_names: [], **attrs)
      project = Project.new({ title: "A Thing", description: "It does things." }.merge(attrs))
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
