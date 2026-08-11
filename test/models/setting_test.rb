# frozen_string_literal: true

require "test_helper"

class SettingTest < ActiveSupport::TestCase
  test "publishing notes stamps the time they were published" do
    setting = Setting.current

    assert_nil setting.patch_notes_published_at

    setting.update!(patch_notes: "The gates open Friday.")

    assert_not_nil setting.patch_notes_published_at
  end

  # The front gate's unread dot compares this stamp against what a browser has
  # already opened, so an unrelated save must not move it — or every admin edit
  # would light the bell for everyone again.
  test "saving an unrelated setting leaves the notes stamp alone" do
    setting = Setting.current
    setting.update!(patch_notes: "Round two is live.")
    published_at = setting.patch_notes_published_at

    travel 1.hour do
      setting.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    end

    assert_equal published_at, setting.reload.patch_notes_published_at
  end

  test "clearing the notes clears the stamp" do
    setting = Setting.current
    setting.update!(patch_notes: "Something happened.")
    setting.update!(patch_notes: "")

    assert_nil setting.patch_notes_published_at
    assert_not setting.patch_notes?
  end
end
