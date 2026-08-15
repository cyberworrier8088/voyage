# frozen_string_literal: true

require "test_helper"

# This job is the only thing in the app that fetches an address off the public
# internet, so most of what is asserted here is what it refuses to fetch.
class FetchAvatarJobTest < ActiveJob::TestCase
  setup do
    @user = create_user
    # A real one-pixel PNG. Active Storage identifies the bytes rather than
    # trusting the header we declare, so a stand-in of the wrong format is
    # stored as the format it actually is.
    @png = Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    )
  end

  def stub_avatar(url, body: @png, type: "image/png", status: 200)
    stub_request(:get, url).to_return(status: status, body: body,
                                      headers: { "Content-Type" => type })
  end

  test "a Slack avatar is downloaded and attached" do
    url = "https://avatars.slack-edge.com/2026/T1-U1-abc/bramric_512.png"
    @user.update!(avatar_url: url)
    stub_avatar(url)

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_predicate @user.reload.avatar, :attached?
    assert_equal "image/png", @user.avatar.content_type
  end

  test "the face on the page is the Slack one once it lands" do
    url = "https://avatars.slack-edge.com/x_512.png"
    @user.update!(avatar_url: url)
    stub_avatar(url)

    assert_match %r{/portraits/}, @user.portrait_url

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_no_match %r{/portraits/}, @user.reload.portrait_url
  end

  # An address that did not come out of `users.info` is the whole reason the
  # allowlist exists. Nothing is requested at all, so a wrong URL cannot be
  # used to make this server talk to somewhere it should not.
  test "a host that is not Slack is never requested" do
    @user.update!(avatar_url: "https://example.com/definitely-a-face.png")

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_requested :get, "https://example.com/definitely-a-face.png"
    assert_not_predicate @user.reload.avatar, :attached?
  end

  test "plain http is refused even on an allowed host" do
    @user.update!(avatar_url: "http://avatars.slack-edge.com/x_512.png")

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_requested :get, "http://avatars.slack-edge.com/x_512.png"
    assert_not_predicate @user.reload.avatar, :attached?
  end

  test "a host that only looks like Slack is refused" do
    url = "https://avatars.slack-edge.com.evil.test/x.png"
    @user.update!(avatar_url: url)

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_requested :get, url
    assert_not_predicate @user.reload.avatar, :attached?
  end

  test "something that is not an image is refused" do
    url = "https://avatars.slack-edge.com/x_512.png"
    @user.update!(avatar_url: url)
    stub_avatar(url, body: "<html>hello</html>", type: "text/html")

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_predicate @user.reload.avatar, :attached?
  end

  test "a body over the cap is abandoned rather than stored" do
    url = "https://avatars.slack-edge.com/x_512.png"
    @user.update!(avatar_url: url)
    stub_avatar(url, body: "x" * (FetchAvatarJob::MAX_BYTES + 1))

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_predicate @user.reload.avatar, :attached?
  end

  # Slack hands out the address of the file itself, so a redirect means the URL
  # is not what it claimed to be. Following one is how a host allowlist gets
  # walked around.
  test "a redirect is not followed" do
    url = "https://avatars.slack-edge.com/x_512.png"
    @user.update!(avatar_url: url)
    stub_request(:get, url).to_return(status: 302, headers: { "Location" => "https://example.com/x.png" })

    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_requested :get, "https://example.com/x.png"
    assert_not_predicate @user.reload.avatar, :attached?
  end

  test "an account with no Slack picture is left with its silhouette" do
    FetchAvatarJob.perform_now(user_id: @user.id)

    assert_not_predicate @user.reload.avatar, :attached?
    assert_match %r{/portraits/}, @user.portrait_url
  end

  test "an account that has gone is not an error" do
    assert_nothing_raised { FetchAvatarJob.perform_now(user_id: 0) }
  end
end
