# frozen_string_literal: true

require "test_helper"

# Ways admin tools could go wrong: an admin suspending themselves or a fellow admin, an announcement image removed
# with no audit row, and a Slack lookup that matches someone else's Slack id breaking the account.
class AdminIntegrityTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_user(admin: true)
    sign_in_as @admin
  end

  test "an admin can't suspend themselves or another admin, but a super admin can suspend an admin" do
    other = create_user(admin: true)

    post suspend_admin_user_path(@admin), params: { reason: "oops" }
    assert_not @admin.reload.suspended?
    post suspend_admin_user_path(other), params: { reason: "dispute" }
    assert_not other.reload.suspended?
    assert_match(/super admin/, flash[:alert])
    follow_redirect!
    File.write(Rails.root.join("tmp/screenshots/admin_suspend_refused.html"), response.body)

    sign_in_as create_user(role: :super_admin)
    post suspend_admin_user_path(other), params: { reason: "dispute" }
    assert other.reload.suspended?
  end

  test "removing an announcement image is audited" do
    announcement = Announcement.create!(title: "News", body: "Things happened.", created_by: @admin)
    announcement.images.attach(screenshot_upload)

    assert_difference -> { AdminAction.where(action: "announcement.image_removed").count }, 1 do
      delete admin_announcement_image_path(announcement, announcement.images.first)
    end
  end

  test "a Slack lookup that finds someone else's Slack id leaves the account alone and still stamps the check" do
    create_user(slack_id: "U_TAKEN")
    member = create_user
    profile = Struct.new(:id, :time_zone, :avatar_url).new("U_TAKEN", nil, nil)

    replacing(Slack::Client, :configured?, -> { true }) do
      replacing(Slack::Directory, :look_up, ->(_) { profile }) do
        assert_not Slack::Directory.refresh!(member)
      end
    end

    assert_nil member.reload.slack_id
    assert member.slack_checked_at.present?
  end

  private

  def replacing(object, name, body)
    original = object.method(name)
    object.singleton_class.send(:define_method, name, &body)
    yield
  ensure
    object.singleton_class.send(:define_method, name, original)
  end
end
