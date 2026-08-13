# frozen_string_literal: true

require "test_helper"

# The middleware that stops sign-in dying as `csrf_detected`. See
# lib/canonical_host.rb for the failure; this pins the behaviour that prevents
# it, because the symptom is three layers away from the cause and nobody will
# connect the two a second time.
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

  # Same host, wrong port is the other half of the same mistake, and it has the
  # same consequence: a cookie jar the provider will not return to.
  test "the port is part of the origin" do
    status, headers, = get("http://localhost:4000/")

    assert_equal 302, status
    assert_equal "http://localhost:3000/", headers["location"]
  end

  # Redirecting a POST across a cookie-jar boundary cannot work — the session
  # and its CSRF token are on the other side — so it is not attempted. Once
  # GETs are canonical there is no page on the wrong origin to post from.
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
