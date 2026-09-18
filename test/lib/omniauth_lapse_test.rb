# frozen_string_literal: true

require "test_helper"

class OmniauthLapseTest < ActiveSupport::TestCase
  Token = Struct.new(:body) do
    def get(_path) = Struct.new(:parsed).new(body)
  end

  def strategy(body)
    OmniAuth::Strategies::Lapse.new(nil).tap do |s|
      s.define_singleton_method(:access_token) { Token.new(body) }
    end
  end

  test "unwraps the ok envelope into uid and info" do
    s = strategy({ "ok" => true, "data" => { "user" => {
      "id" => "abc123", "handle" => "mapmaker", "displayName" => "Cornifer",
      "profilePictureUrl" => "https://x/p.png", "hackatimeId" => "42", "slackId" => "U1" } } })

    assert_equal "abc123", s.uid
    assert_equal "mapmaker", s.info[:handle]
    assert_equal "Cornifer", s.info[:name]
    assert_equal "42", s.info[:hackatime_id]
  end

  test "a refused envelope or a token that fails on /myself still yields an empty identity" do
    assert_equal({}, strategy({ "ok" => false, "error" => "nope" }).raw_info)
    assert_equal({}, strategy("garbage").raw_info)

    failing = OmniAuth::Strategies::Lapse.new(nil)
    failing.define_singleton_method(:access_token) { raise OAuth2::Error.new(OAuth2::Response.new(Faraday::Response.new)) }
    assert_equal({}, failing.raw_info)
    assert_equal "", failing.uid
  end

  test "uses PKCE against the Lapse API host" do
    s = OmniAuth::Strategies::Lapse.new(nil)
    assert s.options.pkce
    assert_equal "https://api.lapse.hackclub.com", s.options.client_options[:site]
    assert_equal "/api/auth/token", s.options.client_options[:token_url]
  end
end
