# frozen_string_literal: true

module Github
  # Read-only, public repositories only. Nothing here downloads release assets or archives.
  class Client
    include HttpJsonClient
    class Error < StandardError; end

    README_MAX_BYTES = 512.kilobytes

    Repo = Data.define(:owner, :name, :subdir) do
      def full_name = "#{owner}/#{name}"
    end

    HOSTS = %w[github.com www.github.com].freeze
    RESERVED_OWNERS = %w[orgs settings marketplace topics collections sponsors apps features].freeze

    # github.com/owner/repo, optionally .git, /tree/<ref>/<subdir> or /blob/... Anything else is nil.
    def self.parse_repo_url(url)
      uri = URI.parse(url.to_s.strip)
      return unless uri.is_a?(URI::HTTP) && HOSTS.include?(uri.host&.downcase)

      owner, name, kind, _ref, *rest = uri.path.to_s.split("/").reject(&:blank?)
      return if owner.blank? || name.blank? || RESERVED_OWNERS.include?(owner.downcase)

      subdir = kind == "tree" && rest.any? ? rest.join("/") : nil
      Repo.new(owner: owner, name: name.delete_suffix(".git"), subdir: subdir)
    rescue URI::InvalidURIError
      nil
    end

    def initialize(token: Rails.application.config.github.token, base_url: Rails.application.config.github.base_url)
      @token = token
      @base_url = base_url
    end

    # nil when GitHub says 404, which is also its answer for a private repo.
    def repo(repo) = get_json("/repos/#{repo.full_name}")

    def readme(repo)
      path = [ "/repos/#{repo.full_name}/readme", repo.subdir ].compact.join("/")
      response = request(path, accept: "application/vnd.github.raw+json")
      return if response.status == 404

      raise_unless_ok(response)
      response.body.to_s.byteslice(0, README_MAX_BYTES).to_s.scrub
    end

    Tree = Data.define(:paths, :truncated)

    def tree(repo, ref)
      body = get_json("/repos/#{repo.full_name}/git/trees/#{ERB::Util.url_encode(ref)}", recursive: 1)
      return Tree.new(paths: [], truncated: false) if body.nil?

      paths = Array(body["tree"]).select { |row| row["type"] == "blob" }.map { |row| row["path"].to_s }
      paths = paths.filter_map { |p| p.delete_prefix("#{repo.subdir}/") if p.start_with?("#{repo.subdir}/") } if repo.subdir
      Tree.new(paths: paths, truncated: body["truncated"] == true)
    end

    def releases(repo) = Array(get_json("/repos/#{repo.full_name}/releases", per_page: 10))

    Commits = Data.define(:count, :latest_sha, :latest_at, :first_at)

    # Two requests: the Link header's last page at per_page=1 is the commit count, and that page is the first commit.
    def commits(repo)
      response = request("/repos/#{repo.full_name}/commits", params: { per_page: 1 })
      return Commits.new(count: 0, latest_sha: nil, latest_at: nil, first_at: nil) if response.status.in?([ 404, 409 ])

      raise_unless_ok(response)
      latest = Array(response.body).first || {}
      last_page = response.headers["link"].to_s[/[?&]page=(\d+)>; rel="last"/, 1]&.to_i
      count = last_page || Array(response.body).size

      first = latest
      if last_page && last_page > 1
        first_response = request("/repos/#{repo.full_name}/commits", params: { per_page: 1, page: last_page })
        raise_unless_ok(first_response)
        first = Array(first_response.body).first || latest
      end

      Commits.new(count: count, latest_sha: latest["sha"],
                  latest_at: commit_time(latest), first_at: commit_time(first))
    end

    Contributor = Data.define(:login, :commits, :additions, :deletions)
    STATS_ATTEMPTS = 3

    # Default branch only. GitHub answers 202 while it builds the stats; after STATS_ATTEMPTS the plain
    # contributors list is used, which has commit counts but no line counts (additions and deletions are nil).
    def contributors(repo)
      STATS_ATTEMPTS.times do |attempt|
        response = request("/repos/#{repo.full_name}/stats/contributors")
        return [] if response.status.in?([ 204, 404 ])
        return contributor_stats(response.body) if response.status == 200 && response.body.is_a?(Array)

        raise_unless_ok(response) unless response.status == 202
        sleep(retry_delay * (attempt + 1))
      end

      Array(get_json("/repos/#{repo.full_name}/contributors", per_page: 100)).map do |row|
        Contributor.new(login: row["login"].to_s, commits: row["contributions"].to_i, additions: nil, deletions: nil)
      end
    end

    private

    def retry_delay = Rails.env.test? ? 0 : 1

    def contributor_stats(rows)
      rows.map do |row|
        weeks = Array(row["weeks"])
        Contributor.new(login: row.dig("author", "login").to_s, commits: row["total"].to_i,
                        additions: weeks.sum { |w| w["a"].to_i }, deletions: weeks.sum { |w| w["d"].to_i })
      end
    end

    def commit_time(row)
      value = row.dig("commit", "committer", "date") || row.dig("commit", "author", "date")
      value && Time.zone.parse(value)
    end

    def get_json(path, params = {})
      response = request(path, params: params)
      return if response.status == 404

      raise_unless_ok(response)
      response.body
    end

    def request(path, params: {}, accept: "application/vnd.github+json")
      connection.get(path, params) do |req|
        req.headers["Accept"] = accept
        req.headers["X-GitHub-Api-Version"] = "2022-11-28"
      end
    rescue Faraday::Error => e
      raise Error, "GitHub request failed: #{e.message}"
    end

    def raise_unless_ok(response)
      return if response.success?

      if response.status.in?([ 403, 429 ]) && response.headers["x-ratelimit-remaining"] == "0"
        raise Error, "GitHub rate limit reached"
      end
      raise Error, "GitHub answered #{response.status}"
    end

    def connection
      @connection ||= build_json_connection(url: @base_url, token: @token).tap do |f|
        f.headers.delete("Authorization") if @token.blank?
        f.headers["User-Agent"] = SafeHttp::USER_AGENT
      end
    end
  end
end
