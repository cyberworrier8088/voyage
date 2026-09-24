# frozen_string_literal: true

require "application_system_test_case"

class OverviewTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    LedgerEntry.grant!(user: @maker, kind: :shipped)
    LedgerEntry.grant!(user: @maker, kind: :approved)
  end

  test "no link has its name cut off" do
    sign_in_as(@maker)
    visit overview_path

    all(".sidebar__link").each do |link|
      spill = page.evaluate_script(<<~JS, link)
        (function (link) {
          const name = link.querySelector(".sidebar__name")
          return name.getBoundingClientRect().width -
                 (link.getBoundingClientRect().width - 2)
        })(arguments[0])
      JS

      assert_operator spill, :<=, 0,
                      "#{link.text.strip.inspect} is #{spill.round}px wider than the link it is on"
    end
  end
end
