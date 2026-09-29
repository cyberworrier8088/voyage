# frozen_string_literal: true

module ProjectChecks
  # Reviewer-only signals; none of these are shown to the owner as a problem.
  class HistoryChecks < Check
    check :commit_history, :info
    check :fork_of, :info
    check :duplicate_repo, :info
    check :committed_binaries, :info
    check :contributors, :info

    FEW_COMMITS = 3
    BINARIES = %w[exe dll msi apk ipa dmg pkg jar scr com appimage deb rpm].freeze

    def commit_history
      commits = ctx.commits
      summary = "#{commits.count} #{'commit'.pluralize(commits.count)}"
      span = [ commits.first_at, commits.latest_at ].compact.map { |t| t.to_date.iso8601 }.uniq.join(" to ")
      evidence = [ ("first #{commits.first_at.to_date.iso8601}" if commits.first_at),
                   ("latest #{commits.latest_at.to_date.iso8601}" if commits.latest_at) ].compact
      return failure(:commit_history, "Only #{summary} (#{span}).", evidence: evidence) if commits.count <= FEW_COMMITS

      pass(:commit_history, "#{summary}, #{span}.", evidence: evidence)
    end

    def fork_of
      info = ctx.repo!
      return pass(:fork_of, "Not a fork.") unless info["fork"]

      parent = info.dig("parent", "full_name") || "another repository"
      failure(:fork_of, "Forked from #{parent}. Check how much is the owner's own work.",
              evidence: [ info.dig("parent", "html_url") ].compact)
    end

    def duplicate_repo
      needle = normalized(ctx.repo_url)
      return if needle.blank?

      others = Project.where.not(user_id: project.user_id).where.not(repo_url: [ nil, "" ])
                      .where("LOWER(repo_url) LIKE ?", "%#{Project.sanitize_sql_like(needle)}%")
                      .includes(:user).limit(20)
                      .select { |other| normalized(other.repo_url) == needle }
      return pass(:duplicate_repo, "No other project uses this repository.") if others.empty?

      failure(:duplicate_repo, "#{others.size} other #{'project'.pluralize(others.size)} by other people use " \
                               "this repository. Fine for a team project; otherwise check for a copy.",
              evidence: others.map { |other| "##{other.id} #{other.title} (#{other.user.display_name})" })
    end

    def committed_binaries
      binaries = with_extension(*BINARIES)
      return pass(:committed_binaries, "None.") if binaries.empty?

      failure(:committed_binaries, "Executables are committed to the repository. Don't run them; check the " \
                                   "source builds them.", evidence: binaries.first(10))
    end

    # The submitter's GitHub login isn't stored, so the repository owner stands in for them.
    def contributors
      people = ctx.contributors.reject { |c| c.login.blank? || c.login.end_with?("[bot]") }
      return pass(:contributors, "No contributor data from GitHub.") if people.empty?

      owner = ctx.github_repo.owner.downcase
      people = people.sort_by { |c| [ c.login.downcase == owner ? 0 : 1, -c.commits ] }
      lines = people.all?(&:additions)
      evidence = people.first(10).map { |c| contribution(c, people, lines) }
      return pass(:contributors, "Only #{people.first.login} has committed.", evidence: evidence) if people.one?

      submitter = people.find { |c| c.login.downcase == owner }
      summary = if submitter
        "#{people.size} people committed. #{submitter.login} (the repository owner) made " \
          "#{share(submitter.commits, people.sum(&:commits))} of the commits" \
          "#{" and #{share(changed(submitter), people.sum { |c| changed(c) })} of the changed lines" if lines}."
      else
        "#{people.size} people committed, and the repository owner (#{ctx.github_repo.owner}) isn't one of them."
      end
      failure(:contributors, "#{summary}#{' Line counts weren\'t ready on GitHub.' unless lines}", evidence: evidence)
    end

    private

    def contribution(person, people, lines)
      text = "#{person.login}: #{person.commits} #{'commit'.pluralize(person.commits)} " \
             "(#{share(person.commits, people.sum(&:commits))})"
      lines ? "#{text}, +#{person.additions}/−#{person.deletions} lines" : text
    end

    def changed(person) = person.additions.to_i + person.deletions.to_i

    def share(part, total) = total.zero? ? "0%" : "#{(100.0 * part / total).round}%"

    def normalized(url)
      if (repo = Github::Client.parse_repo_url(url))
        "github.com/#{repo.full_name}".downcase
      else
        url.to_s.strip.downcase.sub(%r{\Ahttps?://(www\.)?}, "").delete_suffix("/").delete_suffix(".git")
      end
    end
  end
end
