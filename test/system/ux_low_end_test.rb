# frozen_string_literal: true

require "application_system_test_case"

# Low-end pass behind docs/audits/ux-edge-cases.md: slow 3G, 4x CPU slowdown, cache off, 375x667.
# Prints page weight by type and the navigation timings and writes them to
# tmp/screenshots/ux-low-end/report.txt.
class UxLowEndTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :low_end_chrome }

  setup do
    @maker = create_veteran(name: "Aleksandra Wiśniewska-Kowalczyk", username: "aleksandra-wisniewska-kowal2")
    @project = create_shipped_project(user: @maker)
    create_devlog(@project)
  end

  test "member pages load on a throttled phone" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 375, height: 667, deviceScaleFactor: 1, mobile: true)
    sign_in_as @maker
    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.setCacheDisabled", cacheDisabled: true)
    page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline: false, latency: 400, downloadThroughput: 50_000, uploadThroughput: 25_000)
    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 4)

    lines = []
    { "home" => overview_path, "project" => project_path(@project), "shop" => shop_path, "feed" => feed_path,
      "profile" => profile_path(@maker.username), "landing" => root_path }.each do |name, path|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      visit path
      elapsed = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      stats = page.evaluate_script(<<~JS)
        (() => { const res = performance.getEntriesByType("resource"); const by = {}
          const kind = (r) => r.name.match(/\\.woff2?/) ? "font" : r.name.match(/\\.(png|jpe?g|webp|svg|gif|avif)/) || r.name.includes("/rails/active_storage/") ? "img" : r.initiatorType
          for (const r of res) { by[kind(r)] = (by[kind(r)] || 0) + r.transferSize }
          const nav = performance.getEntriesByType("navigation")[0]
          const big = res.filter((r) => r.transferSize > 100000).map((r) => `${r.name.split("/").pop().slice(0, 40)} ${Math.round(r.transferSize / 1024)}kB`)
          return { kb: Object.fromEntries(Object.entries(by).map(([k, v]) => [k, Math.round(v / 1024)])), count: res.length,
                   total: Math.round(Object.values(by).reduce((a, b) => a + b, 0) / 1024),
                   dcl: Math.round(nav.domContentLoadedEventEnd), load: Math.round(nav.loadEventEnd), big } })()
      JS
      lines << "#{name}: #{elapsed}ms to visit, #{stats['count']} requests, #{stats['total']}kB (#{stats['kb'].map { |k, v| "#{k} #{v}kB" }.join(', ')}), DCL #{stats['dcl']}ms, load #{stats['load']}ms, over 100kB: #{stats['big'].join(' | ')}"
      assert_selector "main, #main", visible: :all
    end
    puts lines
    file = Rails.root.join("tmp/screenshots/ux-low-end/report.txt")
    FileUtils.mkdir_p(file.dirname)
    file.write(lines.join("\n") + "\n")
  end
end
