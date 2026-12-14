# frozen_string_literal: true

require "test_helper"

class SlackPhotoRefreshTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  OLD_URL = "https://avatars.slack-edge.com/2026-01-01/old_512.png"
  NEW_URL = "https://avatars.slack-edge.com/2026-12-14/new_512.png"
  PNG = Rails.root.join("test/fixtures/files/screenshot.png")

  setup { Setting.current.update!(launch_stage: "live") }

  def linked_member(**attrs)
    create_user(slack_id: "U0PHOTO", avatar_url: OLD_URL, slack_checked_at: 2.days.ago, **attrs).tap do |user|
      user.avatar.attach(io: StringIO.new("old"), filename: "old.png", content_type: "image/png")
    end
  end

  def slack_has_new_photo
    stub_slack("users.info", ok: true, user: { id: "U0PHOTO", name: "maker", profile: { image_512: NEW_URL } })
    stub_request(:get, NEW_URL).to_return(status: 200, body: PNG.binread, headers: { "Content-Type" => "image/png" })
  end

  test "signing in a day or more after the last check picks up a changed Slack photo" do
    user = linked_member
    slack_has_new_photo

    with_slack_token { perform_enqueued_jobs { sign_in_as(user) } }

    user.reload
    assert_equal NEW_URL, user.avatar_url
    assert_equal PNG.binread, user.avatar.download
    assert_in_delta Time.current, user.slack_checked_at, 1.minute

    artifact = Rails.root.join("tmp/screenshots/slack_photo_refresh.json")
    FileUtils.mkdir_p(artifact.dirname)
    File.write(artifact, { avatar_url: user.avatar_url, checksum: user.avatar.blob.checksum }.to_json)
  end

  test "signing in again within a day asks Slack nothing" do
    user = linked_member(slack_checked_at: 1.hour.ago)

    with_slack_token { perform_enqueued_jobs { sign_in_as(user) } }

    assert_not_requested :get, slack_url("users.info"), query: hash_including({})
    assert_equal OLD_URL, user.reload.avatar_url
  end

  test "a custom avatar is kept when the Slack photo changes" do
    user = linked_member(avatar_parts: { "base" => "any" })
    slack_has_new_photo

    with_slack_token { perform_enqueued_jobs { sign_in_as(user) } }

    assert_equal "old", user.reload.avatar.download
    assert_not_requested :get, NEW_URL
  end
end
