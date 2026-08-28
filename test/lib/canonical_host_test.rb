# frozen_string_literal: true

require "test_helper"

# Middleware that prevents sign-in from dying as `csrf_detected` — see lib/canonical_host.rb.
class CanonicalHostTest < ActiveSupport::TestCase
  APP = ->(_env) { [ 200, { "content-type" => "text/plain" }, [ "ok" ] ] }
  CANONICAL = "http://localhost:3000"

  test "a GET on another host is sent to the same path on the canonical one" do
    status, headers, = get("http://127.0.0.1:3000/projects/7?ref=x")

    assert_equal 302, status
    assert_equal "http://localhost:3000/projects/7?ref=x", headers["location"]
  end

  test "a GET already on the canonical origin is left alone" do
    status, = get("#{CANONICAL}/projects")

    assert_equal 200, status
  end

  test "the port is part of the origin" do
    status, headers, = get("http://localhost:4000/")

    assert_equal 302, status
    assert_equal "http://localhost:3000/", headers["location"]
  end

  # A redirected POST would lose its session/CSRF token across the cookie-jar
  # boundary, so it's passed through instead — GET canonicalization means
  # there's no page on the wrong origin to post from anyway.
  test "unsafe methods are passed through rather than redirected" do
    status, = call(Rack::MockRequest.env_for("http://127.0.0.1:3000/auth/hack_club", method: "POST"))

    assert_equal 200, status
  end

  test "the health check answers on whatever it was dialled on" do
    status, = get("http://10.0.0.4/up")

    assert_equal 200, status
  end

  test "no canonical url configured means the middleware does nothing" do
    status, = CanonicalHost.new(APP, nil).call(Rack::MockRequest.env_for("http://anywhere/"))

    assert_equal 200, status
  end

  private

  def get(url) = call(Rack::MockRequest.env_for(url))

  def call(env) = CanonicalHost.new(APP, CANONICAL).call(env)
end
