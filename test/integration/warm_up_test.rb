require "test_helper"

class WarmUpTest < ActionDispatch::IntegrationTest
  teardown { WarmUp.instance_variable_set(:@ready, nil) }

  test "health check answers 503 until the public pages have been rendered, then 200" do
    create_veteran(username: "warmprofile")
    WarmUp.instance_variable_set(:@ready, Concurrent::AtomicBoolean.new(false))

    get "/up"
    assert_response :service_unavailable

    statuses = Hash.new { |hash, key| hash[key] = [] }
    counter = ->(*, payload) { statuses[payload[:path]] << payload[:status] if payload[:status] }
    ActiveSupport::Notifications.subscribed(counter, "process_action.action_controller") do
      WarmUp.start.join(60)
    end

    get "/up"
    assert_response :success

    assert_equal [ "/", "/home", "/feed", "/shop", "/u/warmprofile" ], WarmUp.paths
    WarmUp.paths.each do |path|
      assert_equal WarmUp::HITS, statuses[path].size, "#{path} was not rendered #{WarmUp::HITS} times"
      assert statuses[path].all? { |status| status < 500 }, "#{path} returned #{statuses[path].uniq}"
    end

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/warm-up-statuses.json"), JSON.pretty_generate(statuses))
  end

  test "warm-up requests carry the app's Host header, which production's host authorization requires" do
    hosts = []
    WarmUp.start(->(env) { hosts << env["HTTP_HOST"]; [ 200, {}, [] ] }).join(5)

    assert_equal [ URI.parse(ENV.fetch("APP_URL", "http://localhost")).authority ], hosts.uniq
  end

  test "an error during warm-up still opens the health check" do
    WarmUp.start(->(_env) { raise "boom" }).join(5)

    get "/up"
    assert_response :success
  end
end
