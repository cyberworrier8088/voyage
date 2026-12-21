# frozen_string_literal: true

module ProjectChecks
  class DemoChecks < Check
    check :demo_host_allowed, :hard
    check :demo_not_repo, :soft
    check :demo_reachable, :hard
    check :demo_video_public, :hard
    check :demo_login_required, :soft
    check :demo_store_listing, :soft

    LOGIN_PATH = %r{/(log-?in|sign[-_]?in|auth|session)s?(/|\z)}i
    PASSWORD_FIELD = /<input\b[^>]*\btype\s*=\s*["']?password\b/i
    TEST_ACCOUNT = /\b(demo|test|guest|sample|reviewer)\s+(account|user|login|credentials)\b|
                    \b(password|passcode|access\s+code)\s*[:=]|\bcredentials\b/ix

    YOUTUBE_HOSTS = %w[youtube.com youtu.be youtube-nocookie.com].freeze
    YOUTUBE_ID = /\A[\w-]{11}\z/
    UNLISTED_VIDEO = "The demo video is unlisted. Demo videos have to be public: change its visibility to " \
                     "public, then run the checks again."

    TRINKET = "Trinket isn't accepted for hosting, because it only shows your code in an online editor. Ship an " \
              "executable, a package (for example on PyPI) or a hosted site instead."

    LOCAL_HOSTS = %w[localhost local internal lan home.arpa localdomain test invalid].freeze

    DISALLOWED_HOSTS = {
      "streamlit.app" => "Streamlit isn't accepted for hosting. Use Vercel, Railway or Nest instead.",
      "streamlit.io" => "Streamlit isn't accepted for hosting. Use Vercel, Railway or Nest instead.",
      "onrender.com" => "Render isn't accepted for hosting. Use Vercel, Railway or Nest instead.",
      "drive.google.com" => "Google Drive links aren't accepted for demos. Upload a video to YouTube or Vimeo, or " \
                            "link an .mp4 on GitHub.",
      "docs.google.com" => "Google Docs links aren't accepted for demos. Link the running project, a release or " \
                           "a video instead.",
      "trinket.io" => TRINKET,
      "freetrinket.io" => TRINKET,
      "scratch.mit.edu" => "Scratch projects aren't accepted. Ship an executable, a package or a hosted site instead."
    }.freeze

    MOD_FILES = %w[fabric.mod.json quilt.mod.json mods.toml neoforge.mods.toml mcmod.info].freeze
    STORE_LISTINGS = {
      minecraft_mod: [
        %w[modrinth.com curseforge.com],
        "This repo is a Minecraft mod, but the demo link isn't a Modrinth or CurseForge page. Link the listing. " \
        "If it's still pending review, say so in the README. If the store rejected it, link proof in the README, " \
        "then a GitHub release with the .jar is fine."
      ],
      browser_extension: [
        %w[chromewebstore.google.com chrome.google.com addons.mozilla.org microsoftedge.microsoft.com],
        "This repo is a browser extension, but the demo link isn't the Chrome Web Store, Firefox Add-ons or " \
        "Microsoft Edge Add-ons. Link the store listing. If it's still pending review, say so in the README. If " \
        "the store rejected it, link proof in the README, then a GitHub release with the zip is fine."
      ],
      blender_addon: [
        %w[extensions.blender.org],
        "This repo is a Blender add-on, but the demo link isn't on extensions.blender.org. Link the listing " \
        "there. If it's still pending review, say so in the README. If it was rejected, link proof in the " \
        "README, then a GitHub release with the zip is fine."
      ]
    }.freeze

    def demo_host_allowed
      host = host_of(ctx.demo_url)
      if local_host?(host)
        return failure(:demo_host_allowed, "The demo link only works on your own computer or network. Host the " \
                                           "project somewhere public, or link a release or a video.",
                       evidence: [ host ])
      end

      rule = DISALLOWED_HOSTS.find { |entry, _| host_matches?(host, [ entry ]) }
      return pass(:demo_host_allowed) if rule.nil?

      failure(:demo_host_allowed, rule.last, evidence: [ host ])
    end

    def demo_not_repo
      return if project.hardware?

      demo = Github::Client.parse_repo_url(ctx.demo_url)
      return pass(:demo_not_repo) if demo.nil? || URI.parse(ctx.demo_url.strip).path.include?("/releases")

      failure(:demo_not_repo, "The demo link goes to a GitHub repository. Link something people can try: the " \
                              "hosted site, a release with a build, a store page or a video. If it can't be " \
                              "hosted (it needs a GPU or other heavy resources), say so in the README.")
    rescue URI::InvalidURIError
      pass(:demo_not_repo)
    end

    def demo_reachable
      return if local_host?(host_of(ctx.demo_url))

      response = ctx.demo_response
      return unreachable(ctx.demo_error) if response.nil?
      return pass(:demo_reachable, "Answered #{response.status}.") if response.ok?

      case response.status
      when 404, 410
        failure(:demo_reachable, "The demo link answers #{response.status} (not found).")
      when 401, 403, 429
        failure(:demo_reachable, "The demo link answered #{response.status}. If it needs a login, put demo " \
                                 "credentials in the README; if it blocks automated checks, ignore this.",
                severity: :soft)
      else
        failure(:demo_reachable, "The demo link answered #{response.status}. Check it's up.", severity: :soft)
      end
    end

    def demo_video_public
      uri = URI.parse(ctx.demo_url.strip)
      host = host_of(ctx.demo_url)
      if host_matches?(host, YOUTUBE_HOSTS)
        youtube_visibility(youtube_video_id(uri, host))
      elsif host_matches?(host, %w[vimeo.com])
        vimeo_visibility(uri)
      end
    rescue URI::InvalidURIError
      nil
    end

    def demo_login_required
      return if local_host?(host_of(ctx.demo_url))

      response = ctx.demo_response
      return if response.nil? || !response.ok? || !response.content_type.include?("html")

      login = URI.parse(response.url).path.to_s.match?(LOGIN_PATH) || response.body.to_s.match?(PASSWORD_FIELD)
      return pass(:demo_login_required) unless login
      return pass(:demo_login_required, "The README has a test account.") if readme_text.match?(TEST_ACCOUNT)

      failure(:demo_login_required, "The demo asks for a login. Add a test account in the README so reviewers " \
                                    "don't have to sign up with their own email.", evidence: [ response.url ])
    rescue URI::InvalidURIError
      nil
    end

    def demo_store_listing
      return unless ctx.github?

      kind, evidence = store_project_kind
      return if kind.nil?

      hosts, message = STORE_LISTINGS.fetch(kind)
      return pass(:demo_store_listing) if host_matches?(host_of(ctx.demo_url), hosts)

      failure(:demo_store_listing, message, evidence: evidence)
    end

    private

    def store_project_kind
      mod = paths.select { |path| File.basename(path).in?(MOD_FILES) }
      return [ :minecraft_mod, mod ] if mod.any?

      blender = paths.select { |path| File.basename(path) == "blender_manifest.toml" }
      return [ :blender_addon, blender ] if blender.any?

      extension = files_containing("manifest.json", /"manifest_version"\s*:/)
      return [ :browser_extension, extension ] if extension.any?

      addon = files_containing("__init__.py", /^bl_info\s*=/)
      [ :blender_addon, addon ] if addon.any?
    end

    # ctx.files has a shared fetch budget, so only the two files nearest the repo root are read.
    def files_containing(basename, pattern)
      found = paths.select { |path| File.basename(path) == basename && !path.include?("node_modules/") }
                   .min_by(2) { |path| path.count("/") }
      return [] if found.empty?

      ctx.files(found).select { |_, text| text.match?(pattern) }.keys
    end

    def readme_text
      ctx.readme.to_s
    rescue Context::Skip
      ""
    end

    def youtube_video_id(uri, host)
      segments = uri.path.to_s.split("/").compact_blank
      id =
        if host == "youtu.be"
          segments.first
        elsif segments.first.in?(%w[shorts embed live v])
          segments.second
        elsif segments.first == "watch"
          query_param(uri, "v")
        end
      id if id.to_s.match?(YOUTUBE_ID)
    end

    def youtube_visibility(video_id)
      return if video_id.nil?

      case Youtube::Client.new.privacy_status(video_id)
      when "public" then pass(:demo_video_public)
      when "unlisted" then failure(:demo_video_public, UNLISTED_VIDEO, evidence: [ video_id ])
      else failure(:demo_video_public, "The demo video is private or has been removed. Make it public, or " \
                                       "link a different video.", evidence: [ video_id ])
      end
    end

    # Vimeo puts a hash after the video id in an unlisted video's link: vimeo.com/<id>/<hash> or ?h=<hash>.
    def vimeo_visibility(uri)
      segments = uri.path.to_s.split("/").compact_blank
      id_index = segments.index { |segment| segment.match?(/\A\d+\z/) }
      return if id_index.nil?

      hash = segments[id_index + 1] || query_param(uri, "h")
      return pass(:demo_video_public) unless hash.to_s.match?(/\A\h+\z/)

      failure(:demo_video_public, UNLISTED_VIDEO, evidence: [ segments[id_index] ])
    end

    def query_param(uri, name)
      URI.decode_www_form(uri.query.to_s).assoc(name)&.last
    end

    def local_host?(host)
      return false if host.blank?
      return SafeHttp.blocked_address?(host.delete_prefix("[").delete_suffix("]")) if ip_literal?(host)

      !host.include?(".") || host_matches?(host, LOCAL_HOSTS)
    end

    def ip_literal?(host) = host.match?(/\A[\d.]+\z/) || host.include?(":")

    def unreachable(error)
      case error
      when SafeHttp::Blocked
        failure(:demo_reachable, "The demo link points to a private or local address. Use a public URL " \
                                 "anyone can open.")
      when SafeHttp::Unresolvable
        failure(:demo_reachable, "The demo link's domain doesn't exist.")
      when SafeHttp::Timeout
        Result.error(:demo_reachable, :soft, "The demo link took too long to answer. Check it's up.")
      else
        failure(:demo_reachable, "The demo link couldn't be opened (#{error&.message}).", severity: :soft)
      end
    end
  end
end
