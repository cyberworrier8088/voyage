# frozen_string_literal: true

module ProjectChecks
  class DemoChecks < Check
    check :demo_host_allowed, :hard
    check :demo_not_repo, :soft
    check :demo_reachable, :hard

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

    private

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
