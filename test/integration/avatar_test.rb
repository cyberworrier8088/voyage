# frozen_string_literal: true

require "test_helper"

class AvatarTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "a prize-only part saves only once it's unlocked, and the picker greys it out until then" do
    user = create_user(username: "tilde")
    sign_in_as(user)

    get settings_path(tab: "profile")
    assert_select ".avatar-maker__option--locked input[value='9'][disabled]"
    assert_select ".avatar-maker__option--locked", count: Avatar::LOCKED.values.sum(&:size)

    patch avatar_path, params: { avatar: { headwear: "9" } }
    assert_equal Avatar::DEFAULT["headwear"], user.reload.avatar_parts["headwear"]

    user.unlocks.create!(kind: :avatar_part, key: "headwear/9")
    patch avatar_path, params: { avatar: { headwear: "9" } }
    assert_equal "9", user.reload.avatar_parts["headwear"]

    get settings_path(tab: "profile")
    assert_select ".avatar-maker__option--locked input[value='9']", count: 0
    assert_select "input[value='9'][checked]"
  end

  test "saving parts composes a png, keeps the parts and stops the Slack photo fetch overwriting it" do
    user = create_user(username: "tilde", avatar_url: "https://avatars.slack-edge.com/old.png")
    sign_in_as(user)

    patch avatar_path, params: { avatar: { left_eye: "3", right_eye: "3", mouth: "9", neckwear: "none", headwear: "14",
                                           headwear_flip: "1", bogus: "x" } }
    assert_redirected_to settings_path(tab: "profile")

    user.reload
    assert_equal "3", user.avatar_parts["left_eye"]
    assert_equal "14", user.avatar_parts["headwear"]
    assert_equal "1", user.avatar_parts["headwear_flip"]
    assert_equal "none", user.avatar_parts["neckwear"]
    assert_equal "circle", user.avatar_parts["background"]
    assert_not user.avatar_parts.key?("bogus")
    assert user.avatar.attached?
    assert_equal "image/png", user.avatar.content_type

    before = user.avatar.blob.checksum
    perform_enqueued_jobs { FetchAvatarJob.perform_later(user_id: user.id) }
    assert_equal before, user.reload.avatar.blob.checksum

    File.binwrite(Rails.root.join("tmp/screenshots/avatar-composed.png"), user.avatar.download)
  end

  test "an unknown part falls back to the default rather than failing" do
    user = create_user(username: "tilde")
    sign_in_as(user)

    patch avatar_path, params: { avatar: { left_eye: "99", background: "../etc", body_color: "231339", face_color: "ffffff",
                                           headwear_flip: "yes" } }
    assert_redirected_to settings_path(tab: "profile")
    assert_equal Avatar::DEFAULT.slice("left_eye", "background", "body_color", "face_color", "headwear_flip"),
                 user.reload.avatar_parts.slice("left_eye", "background", "body_color", "face_color", "headwear_flip")

    patch avatar_path, params: { avatar: { face_color: "231339", neckwear_color: "6FBE55" } }
    assert_equal({ "face_color" => "231339", "neckwear_color" => "6fbe55" },
                 user.reload.avatar_parts.slice("face_color", "neckwear_color"))
  end

  test "the download and the Slack photo carry the spiral and wordmark, the profile portrait doesn't" do
    user = create_user(username: "tilde", slack_user_token: "xoxp-test")
    sign_in_as(user)
    user.save_avatar!(Avatar::DEFAULT)
    plain = Vips::Image.new_from_buffer(user.avatar.download, "")

    get export_avatar_path, params: { avatar: { left_eye: "3" } }
    assert_response :success
    assert_equal "image/png", response.media_type
    assert_includes response.headers["Content-Disposition"], 'attachment; filename="voyage-avatar.png"'
    branded = Vips::Image.new_from_buffer(response.body, "")
    corner = [ 24, 24, 64, 64 ]
    assert_operator (branded.crop(*corner) - plain.crop(*corner)).abs.max, :>, 100, "no spiral in the top left"
    corner = [ 512 - 88, 512 - 72, 64, 48 ]
    assert_operator (branded.crop(*corner) - plain.crop(*corner)).abs.max, :>, 100, "no wordmark in the bottom right"
    File.binwrite(Rails.root.join("tmp/screenshots/avatar-export.png"), response.body)

    uploaded = nil
    stub_request(:post, "https://slack.com/api/users.setPhoto").with { |request| uploaded = request.body; true }
      .to_return(body: { ok: true }.to_json, headers: { "Content-Type" => "application/json" })
    SlackPhotoJob.perform_now(user_id: user.id)
    assert_includes uploaded.b, Avatar.compose(Avatar::DEFAULT, branded: true).b
  end

  test "a hand is only kept with the raised arm on that side" do
    user = create_user(username: "tilde")
    sign_in_as(user)

    patch avatar_path, params: { avatar: { left_arm: "2", left_hand: "5", right_arm: "4", right_hand: "5" } }
    assert_equal({ "left_hand" => "none", "right_hand" => "5" }, user.reload.avatar_parts.slice("left_hand", "right_hand"))
  end

  test "the Slack push is queued only when Slack is connected and asked for" do
    user = create_user(username: "tilde", slack_user_token: "xoxp-test")
    sign_in_as(user)

    assert_enqueued_with(job: SlackPhotoJob, args: [ { user_id: user.id } ]) do
      patch avatar_path, params: { avatar: { left_eye: "3" }, slack_photo: "1" }
    end

    assert_no_enqueued_jobs(only: SlackPhotoJob) do
      patch avatar_path, params: { avatar: { left_eye: "4" } }
    end

    user.update!(slack_user_token: nil)
    assert_no_enqueued_jobs(only: SlackPhotoJob) do
      patch avatar_path, params: { avatar: { left_eye: "5" }, slack_photo: "1" }
    end
  end

  test "the Slack photo job uploads the composite with the member's own token" do
    user = create_user(username: "tilde", slack_user_token: "xoxp-test")
    user.save_avatar!(Avatar::DEFAULT)

    upload = stub_request(:post, "https://slack.com/api/users.setPhoto")
      .with(headers: { "Authorization" => "Bearer xoxp-test" }) { |request| request.body.include?("image/png") }
      .to_return(body: { ok: true }.to_json, headers: { "Content-Type" => "application/json" })

    SlackPhotoJob.perform_now(user_id: user.id)
    assert_requested upload
  end

  test "a revoked Slack token is forgotten by the job" do
    user = create_user(username: "tilde", slack_user_token: "xoxp-test")
    user.save_avatar!(Avatar::DEFAULT)

    stub_request(:post, "https://slack.com/api/users.setPhoto")
      .to_return(body: { ok: false, error: "token_revoked" }.to_json, headers: { "Content-Type" => "application/json" })

    SlackPhotoJob.perform_now(user_id: user.id)
    assert_nil user.reload.slack_user_token
  end

  test "connecting Slack stores the user token and pushes an existing avatar" do
    user = create_user(username: "tilde")
    user.save_avatar!(Avatar::DEFAULT)
    sign_in_as(user)

    OmniAuth.config.mock_auth[:slack] = OmniAuth::AuthHash.new(
      provider: "slack", uid: "U123", info: { scope: "users.profile:write" },
      credentials: { token: "xoxp-live", expires: false }
    )

    assert_enqueued_with(job: SlackPhotoJob) do
      get "/auth/slack/callback"
    end
    assert_redirected_to settings_path(tab: "profile")
    assert_equal "xoxp-live", user.reload.slack_user_token

    revoke = stub_request(:post, "https://slack.com/api/auth.revoke")
      .with(headers: { "Authorization" => "Bearer xoxp-live" })
      .to_return(body: { ok: true, revoked: true }.to_json, headers: { "Content-Type" => "application/json" })
    delete slack_connection_path
    assert_nil user.reload.slack_user_token
    assert_requested revoke
  end

  test "connecting a Slack account other than the one on the profile is refused" do
    user = create_user(username: "tilde", slack_id: "U123")
    sign_in_as(user)

    OmniAuth.config.mock_auth[:slack] = OmniAuth::AuthHash.new(
      provider: "slack", uid: "U999", info: { scope: "users.profile:write" },
      credentials: { token: "xoxp-other", expires: false }
    )
    get "/auth/slack/callback"
    assert_redirected_to settings_path(tab: "profile")
    assert_nil user.reload.slack_user_token
  end

  test "a malformed avatar param saves the defaults instead of failing" do
    user = create_user(username: "tilde")
    sign_in_as(user)

    patch avatar_path, params: { avatar: "x" }
    assert_redirected_to settings_path(tab: "profile")
    assert_equal Avatar::DEFAULT, user.reload.avatar_parts
  end

  test "removing the avatar clears the parts and fetches the Slack photo again" do
    user = create_user(username: "tilde", avatar_url: "https://avatars.slack-edge.com/old.png")
    user.save_avatar!(Avatar::DEFAULT)
    sign_in_as(user)

    assert_enqueued_with(job: FetchAvatarJob, args: [ { user_id: user.id } ]) do
      delete avatar_path
    end
    assert_redirected_to settings_path(tab: "profile")
    assert_not user.reload.custom_avatar?
    assert_not user.avatar.attached?
  end
end
