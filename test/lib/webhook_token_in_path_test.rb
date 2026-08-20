# frozen_string_literal: true

require "test_helper"

# The middleware that keeps the webhook secret out of the log.
class WebhookTokenInPathTest < ActiveSupport::TestCase
  # The env the middleware handed on, plus the app's own answer.
  def call(path, env = {})
    seen = nil
    app = lambda do |inner|
      seen = inner
      [ 200, {}, [ "ok" ] ]
    end
    WebhookTokenInPath.new(app).call({
      "PATH_INFO" => path,
      "ORIGINAL_FULLPATH" => path,
      "REQUEST_URI" => "https://example.com#{path}"
    }.merge(env))
    seen
  end

  test "a token in the path becomes a header and leaves the path" do
    env = call("/webhooks/fraud/outcome/s3cret")

    assert_equal "s3cret", env["HTTP_X_WEBHOOK_TOKEN"]
    assert_equal "/webhooks/fraud/outcome", env["PATH_INFO"]
  end

  test "every copy of the path is rewritten, because loggers read all three" do
    env = call("/webhooks/fraud/outcome/s3cret")

    assert_equal "/webhooks/fraud/outcome", env["ORIGINAL_FULLPATH"]
    assert_equal "https://example.com/webhooks/fraud/outcome", env["REQUEST_URI"]
    assert_not env.values_at("PATH_INFO", "ORIGINAL_FULLPATH", "REQUEST_URI").any? { |v| v.include?("s3cret") }
  end

  test "a trailing slash is tolerated" do
    assert_equal "s3cret", call("/webhooks/fraud/outcome/s3cret/")["HTTP_X_WEBHOOK_TOKEN"]
  end

  test "an escaped token is unescaped, because the path it came from was encoded" do
    assert_equal "s3 cret", call("/webhooks/fraud/outcome/s3%20cret")["HTTP_X_WEBHOOK_TOKEN"]
  end

  test "a header already set wins and the path is left alone" do
    env = call("/webhooks/fraud/outcome/from-path", "HTTP_X_WEBHOOK_TOKEN" => "from-header")

    assert_equal "from-header", env["HTTP_X_WEBHOOK_TOKEN"]
  end

  test "any other path is passed through untouched" do
    env = call("/projects/12")

    assert_equal "/projects/12", env["PATH_INFO"]
    assert_nil env["HTTP_X_WEBHOOK_TOKEN"]
  end

  test "the route without a token is passed through untouched" do
    env = call("/webhooks/fraud/outcome")

    assert_equal "/webhooks/fraud/outcome", env["PATH_INFO"]
    assert_nil env["HTTP_X_WEBHOOK_TOKEN"]
  end
end
