# frozen_string_literal: true

module ProjectChecks
  class ReleaseChecks < Check
    check :release_present, :soft

    INSTALLED_PLATFORMS = %w[windows macos linux android ios].freeze

    STORE_HOSTS = %w[
      itch.io pypi.org npmjs.com crates.io rubygems.org pkg.go.dev hub.docker.com nuget.org
      play.google.com apps.apple.com testflight.apple.com f-droid.org apps.microsoft.com
      flathub.org snapcraft.io store.steampowered.com modrinth.com curseforge.com
      chromewebstore.google.com chrome.google.com addons.mozilla.org marketplace.visualstudio.com
    ].freeze

    def release_present
      platforms = project.platforms & INSTALLED_PLATFORMS
      return unless project.software? && platforms.any?

      host = host_of(ctx.demo_url)
      return pass(:release_present, "The demo link is a store or package page.") if host_matches?(host, STORE_HOSTS)

      with_assets = ctx.releases.select { |release| Array(release["assets"]).any? }
      if with_assets.any?
        names = with_assets.flat_map { |r| Array(r["assets"]).map { |a| a["name"] } }
        return pass(:release_present, "#{with_assets.size} #{'release'.pluralize(with_assets.size)} with files.",
                    evidence: names)
      end

      labels = platforms.map { |key| Project::PLATFORMS.fetch(key) }.to_sentence
      failure(:release_present, "This runs on #{labels}, but there's no GitHub release with a build to download " \
                                "and the demo link isn't a store or package page. Add a release with the built " \
                                "app attached (the source code zip alone doesn't count).")
    end
  end
end
