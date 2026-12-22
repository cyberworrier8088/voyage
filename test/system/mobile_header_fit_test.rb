require "application_system_test_case"

class MobileHeaderFitTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_header_fit_chrome }

  test "account and navigation controls fit narrow phones" do
    browser = page.driver.browser
    sign_in_as create_veteran
    [ 320, 360, 390 ].each do |width|
      browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 844,
                                                                deviceScaleFactor: 1, mobile: true)
      visit projects_path
      account = find(".band__account")
      assert_operator account.rect.x + account.rect.width, :<=, width
      side = find(".band__side", match: :first)
      menu = find(".band__menu")
      assert_operator side.rect.x + side.rect.width, :<=, menu.rect.x
      assert_selector "button[aria-label='Settings']"
      screenshot "mobile-header-#{width}"
    end
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
