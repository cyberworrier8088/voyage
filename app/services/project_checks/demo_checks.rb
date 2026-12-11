# frozen_string_literal: true

module ProjectChecks
  class DemoChecks < Check
    check :demo_host_allowed, :hard
    check :demo_not_repo, :soft
    check :demo_reachable, :hard
    check :demo_video_public, :hard
    check :demo_login_required, :soft

    LOGIN_PATH = %r{/(log-?in|sign[-_]?in|auth|session)s?(/|\z)}i
    PASSWORD_FIELD = /<input\b[^>]*\btype\s*=\s*["']?password\b/i
    TEST_ACCOUNT = /\b(demo|test|guest|sample|reviewer)\s+(account|user|login|credentials)\b|
                    \b(password|passcode|access\s+code)\s*[:=]|\bcredentials\b/ix

    YOUTUBE_HOSTS = %w[youtube.com youtu.be youtube-nocookie.com].freeze
    YOUTUBE_ID = /\A[\w-]{11}\z/
    UNLISTED_VIDEO = "The demo video is unlisted. Demo videos have to be public: change its visibility to " \
                     "public, then run the checks again."

    LOCAL_HOSTS = %w[localhost local internal lan home.arpa localdomain test invalid].freeze

    DISALLOWED_HOSTS = {
      "streamlit.app" => "Streamlit isn't accepted for hosting. Use Vercel, Render, Railway or Nest instead.",
      "streamlit.io" => "Streamlit isn't accepted for hosting. Use Vercel, Render, Railway or Nest instead.",
      "drive.google.com" => "Google Drive links aren't accepted for demos. Upload a video to YouTube or Vimeo, or " \
                            "link an .mp4 on GitHub.",
      "docs.google.com" => "Google Docs links aren't accepted for demos. Link the running project, a release or " \
                           "a video instead."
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

    private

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
          CGI.parse(uri.query.to_s)["v"].first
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

      hash = segments[id_index + 1] || CGI.parse(uri.query.to_s)["h"].first
      return pass(:demo_video_public) unless hash.to_s.match?(/\A\h+\z/)

      failure(:demo_video_public, UNLISTED_VIDEO, evidence: [ segments[id_index] ])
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
