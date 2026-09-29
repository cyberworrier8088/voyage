# frozen_string_literal: true

module ProjectChecks
  # What the checks read, fetched once and lazily. Raises Skip when a check depends on a repo that isn't there.
  class Context
    class Skip < StandardError; end

    attr_reader :project, :repo_url, :demo_url

    def initialize(project:, repo_url:, demo_url:, github: Github::Client.new)
      @project = project
      @repo_url = repo_url.to_s
      @demo_url = demo_url.to_s
      @github = github
    end

    def github_repo = @github_repo ||= Github::Client.parse_repo_url(repo_url)

    def github? = github_repo.present?

    def repo_info
      return @repo_info if defined?(@repo_info)

      @repo_info = github? ? @github.repo(github_repo) : nil
    end

    def repo!
      raise Skip, "Only GitHub repositories are checked automatically; a reviewer will look at this one." unless github?
      raise Skip, "Skipped because the repository couldn't be read." if repo_info.nil? || repo_info["size"].to_i.zero?

      repo_info
    end

    def readme
      return @readme if defined?(@readme)

      repo!
      @readme = @github.readme(github_repo)
    end

    def readme!
      readme.presence || raise(Skip, "Skipped because there's no README.")
    end

    def tree
      @tree ||= @github.tree(github_repo, repo!["default_branch"].presence || "HEAD")
    end

    def releases = @releases ||= repo! && @github.releases(github_repo)

    def commits = @commits ||= repo! && @github.commits(github_repo)

    def contributors = @contributors ||= repo! && @github.contributors(github_repo)

    def demo_response
      return @demo_response if defined?(@demo_response)

      @demo_error = nil
      @demo_response = SafeHttp.get(demo_url, max_bytes: 256.kilobytes)
    rescue SafeHttp::Error => e
      @demo_error = e
      @demo_response = nil
    end

    def demo_error
      demo_response
      @demo_error
    end
  end
end
