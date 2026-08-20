# frozen_string_literal: true

require "test_helper"

class FraudHelperTest < ActionView::TestCase
  include FraudHelper

  test "the Telescreen link carries the account, the projects and the day range" do
    project = create_project(hackatime_names: %w[alpha beta])
    project.user.update!(hackatime_user_id: "10")

    url = telescreen_url(project, from: Time.utc(2026, 8, 12, 9), to: Time.utc(2026, 8, 19, 20))
    query = Rack::Utils.parse_query(URI(url).query)

    assert_equal "10", query["u"]
    assert_equal "alpha,beta", query["p"]
    assert_equal "2026-08-12-2026-08-19", query["d"]
  end

  # Half a range would quietly show everything on one side of it.
  test "the link is unfiltered when only one end of the range is known" do
    project = create_project(hackatime_names: %w[alpha])
    project.user.update!(hackatime_user_id: "10")

    url = telescreen_url(project, from: Time.utc(2026, 8, 12))

    assert_not_includes url, "d="
  end

  test "no Hackatime account means no link at all" do
    assert_nil telescreen_url(create_project)
  end
end
