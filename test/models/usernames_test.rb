# frozen_string_literal: true

require "test_helper"

class UsernamesTest < ActiveSupport::TestCase
  test "folds case and whitespace so one name is one page" do
    assert_equal "aldren", Usernames.normalize("  Aldren \n")
    assert_nil Usernames.normalize("   ")
  end

  test "the pattern the browser checks accepts exactly what the model does" do
    browser = /\A#{Usernames::HTML_PATTERN}\z/

    %w[ab maker-1 maker_1 a0 abcdefghij].each do |name|
      assert_match Usernames::FORMAT, name
      assert_match browser, name
    end

    [ "a", "-maker", "_maker", "mak er", "maker!", "a" * 31 ].each do |name|
      assert_no_match Usernames::FORMAT, name
      assert_no_match browser, name
    end
  end

  # ^ and $ match a line in Ruby rather than the string, which would let
  # "admin\nnotadmin" through a pattern that looks right.
  test "a newline cannot smuggle a second name in" do
    assert_no_match Usernames::FORMAT, "admin\nnotadmin"
  end

  test "staff-sounding names are reserved" do
    %w[admin staff moderator support official aldren].each do |name|
      assert Usernames.reserved?(name), "#{name} should be reserved"
    end
  end

  # A route added later must not quietly become available as a username.
  test "every first path segment the router answers on is reserved" do
    %w[projects inventory skills leaderboard onboarding admin review u profile].each do |name|
      assert Usernames.reserved?(name), "#{name} is a real path and should be reserved"
    end
  end

  test "an ordinary name is not reserved" do
    assert_not Usernames.reserved?("bramric")
  end

  test "a name is cut down to the alphabet rather than rejected" do
    assert_equal "bram-the-quick", Usernames.slug("Bram the Quick!")
    assert_equal "a-b", Usernames.slug("a  --__  b")
    assert_nil Usernames.slug("!!")
  end

  test "a collision gets the next number rather than a random string" do
    create_user(username: "bram")

    assert_equal "bram2", Usernames.available("bram")
  end

  test "a name somebody used to answer to is still taken" do
    user = create_user(username: "bram")
    user.rename!("corr")

    assert Usernames.taken?("bram")
    assert_equal "bram2", Usernames.available("bram")
  end

  test "the Slack handle is what a new account is offered" do
    user = create_user(slack_id: "U1", character_name: "Bramric")
    Rails.application.config.slack.token = "xoxb-test"
    stub_slack("users.info", ok: true, user: { id: "U1", name: "bram.handle", profile: {} })

    assert_equal "bram-handle", Usernames.suggest_for(user)
  ensure
    Rails.application.config.slack.token = nil
  end

  test "no Slack, no problem: the character name is the fallback" do
    user = create_user(character_name: "Bramric")

    assert_equal "bramric", Usernames.suggest_for(user)
  end

  test "an account with nothing usable still gets a name" do
    user = create_user(character_name: nil, name: nil)

    assert_match Usernames::FORMAT, Usernames.suggest_for(user)
  end
end
