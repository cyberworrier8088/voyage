# frozen_string_literal: true

module ProjectChecks
  class RepoChecks < Check
    check :repo_public, :hard
    check :source_present, :hard

    DOC_NAMES = /\A(readme|license|licence|copying|changelog|contributing|code_of_conduct|security|authors|notice)\b/i
    NON_SOURCE_EXTENSIONS = %w[md markdown txt rst png jpg jpeg gif svg webp avif bmp ico mp4 webm mov pdf].freeze

    def repo_public
      if !ctx.github? && Github::Client.github_url?(ctx.repo_url)
        return failure(:repo_public, "This GitHub link is a profile or page, not a repository. Link to " \
                                     "github.com/<you>/<project>.")
      end
      return reachable_elsewhere unless ctx.github?

      info = ctx.repo_info
      if info.nil?
        return failure(:repo_public, "We couldn't find a public GitHub repository at this link. Check the " \
                                     "repository is public and the link is right.")
      end
      if ctx.moved_to
        return failure(:repo_public, "This repository was renamed or moved to github.com/#{ctx.moved_to}. Update " \
                                     "the repository link to the new address, then check again.")
      end
      if ctx.repo_empty?
        return failure(:repo_public, "The repository is empty. Push your code, then check again.")
      end

      pass(:repo_public, "#{info['full_name']} is public.")
    end

    def source_present
      return pass(:source_present, "The repository is too large to scan. This check passed by default.") if ctx.tree.truncated

      source = paths.reject { |path| non_source?(path) }
      if source.empty?
        return failure(:source_present, "The repository only has a README, licence or images. Push the " \
                                        "project's source files (code, or design files for hardware).")
      end

      pass(:source_present, "#{source.size} source #{'file'.pluralize(source.size)}.")
    end

    private

    def non_source?(path)
      name = File.basename(path)
      path.start_with?(".github/") || name.start_with?(".") || name.match?(DOC_NAMES) ||
        NON_SOURCE_EXTENSIONS.include?(extension(path))
    end

    def reachable_elsewhere
      response = SafeHttp.get(ctx.repo_url, max_bytes: 64.kilobytes)
      if response.status.in?([ 404, 410 ])
        return failure(:repo_public, "The repository link answers #{response.status} (not found). Check it's " \
                                     "public and the link is right.")
      end

      pass(:repo_public, "The repository link loads. Only GitHub repositories are checked in detail; a " \
                         "reviewer will check this one by hand.")
    rescue SafeHttp::Blocked, SafeHttp::Unresolvable => e
      failure(:repo_public, "The repository link doesn't point to a public site (#{e.message}).")
    end
  end
end
