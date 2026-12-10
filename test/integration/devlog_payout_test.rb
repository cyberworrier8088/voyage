# frozen_string_literal: true

require "test_helper"

class DevlogPayoutTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_project(hackatime_names: %w[thing])
    @user = @project.user
    track(0)
    sign_in_as(@user)
  end

  def track(hours)
    @project.hackatime_links.first.update!(counted_seconds: (hours * 3600).to_i)
    @project.reload
  end

  def post_devlog
    post project_devlogs_path(@project),
         params: { devlog: { body: "Wired the ledger up to the coins page and fixed the off-by-one." } }
    assert_redirected_to project_path(@project)
    @project.devlogs.reorder(:id).last
  end

  def preview
    get project_path(@project)
    assert_response :success
    css_select(".devlog-payout").first&.text.to_s.squish
  end

  test "devlogs pay 1 coin per 4 tracked hours, up to 2, with leftover time carried over" do
    assert_match "covers 0m and earns 0 coins. 4h more earns the next coin.", preview
    assert_equal 0, post_devlog.coins

    track(5)
    assert_match "covers 5h and earns 1 coin. 3h more earns the next coin.", preview
    first = post_devlog
    assert_equal [ 1, 1.hour.to_i ], [ first.coins, first.carried_seconds ]

    track(8)
    assert_match "covers 3h and earns 1 coin.", preview, "1h carried over plus 3h new is 4h"
    assert_equal 1, post_devlog.coins

    track(20)
    assert_match "covers 12h and earns 2 coins. That's the most one devlog can earn.", preview
    capped = post_devlog
    assert_equal [ 2, 0 ], [ capped.coins, capped.carried_seconds ], "time past 8h is not carried"

    File.write(Rails.root.join("tmp/devlog_payout_preview.html").tap { FileUtils.mkdir_p(it.dirname) }, response.body)

    reviewer = create_reviewer
    @project.ship!(actor: @user)
    release_project(@project.reload, reviewer: reviewer)

    assert_equal [ 0, 1, 1, 2 ], LedgerEntry.where(kind: :devlogged, source: @project.devlogs).order(:id).pluck(:coins)
  end

  test "a devlog can be posted right after another one" do
    track(1)
    post_devlog

    get project_path(@project)
    assert_select ".devlog-post:not([disabled])"
    assert_difference -> { @project.devlogs.count }, 1 do
      post_devlog
    end
  end

  test "shop hour estimates are the same as under the 2 coins per 8 hours rule" do
    assert_equal (1000 / 6.75).ceil, ShopItem.hours_for_coins(1000, devlogs: true)
  end
end
