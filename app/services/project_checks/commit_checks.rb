# frozen_string_literal: true

module ProjectChecks
  class CommitChecks < Check
    check :new_commits, :hard
    check :web_commits, :soft

    WEB_COMMITTER = "web-flow"
    WEB_TEMPLATES = [ /\A(?:Update|Create|Delete|Add) (\S+)\z/, /\ARename \S+ to (\S+)\z/, /\AAdd files via upload\z/ ].freeze
    DOC_FILE = /(\.(md|markdown|txt|rst)|\A(LICENSE|LICENCE|COPYING|CNAME|\.gitignore)[^\/]*)\z/i

    # Committer dates can be set by hand, so this is a minimum bar, not proof of work.
    def new_commits
      since, label = cutoff
      return if since.nil?
      return pass(:new_commits, "There are commits since #{label}.") if ctx.commits_since?(since)

      failure(:new_commits, "There are no commits since #{label}. Push the work you're shipping, then check again.",
              evidence: [ since.to_date.iso8601 ])
    end

    def web_commits
      rows = ctx.commit_list.reject(&:merge)
      owner = ctx.github_repo.owner.downcase
      own = rows.select { |row| row.author_login.downcase == owner }
      code = (own.presence || rows).reject { |row| doc_only?(row) }
      return if code.empty?

      web = code.select { |row| web_template?(row) }
      return pass(:web_commits, "#{code.size - web.size} of #{code.size} commits were made with git.") if web.size < code.size

      failure(:web_commits, "Every commit was made in GitHub's web editor or by uploading files. Reviewers want to " \
                            "see the project built up in git over time; if you worked somewhere else, say where " \
                            "in the README.", evidence: web.first(5).map(&:message))
    end

    private

    # While the project is in review or approved, its newest snapshot is the ship being checked, not the one before.
    def cutoff
      snapshots = project.ship_snapshots.newest_first.to_a
      snapshots.shift if project.submitted? || project.approved?
      last_ship = snapshots.first&.window_end_at
      start = project.user.counting_start_on&.in_time_zone&.beginning_of_day
      return [ last_ship, "you last shipped this project (#{last_ship.to_date.iso8601})" ] if last_ship && (start.nil? || last_ship > start)
      return [ start, "the program started (#{start.to_date.iso8601})" ] if start

      nil
    end

    def web_template?(row) = row.committer_login == WEB_COMMITTER && template_match(row.message).present?

    def doc_only?(row)
      return true if row.committer_login == WEB_COMMITTER && row.message == "Initial commit"

      file = template_match(row.message)&.captures&.first
      file.present? && File.basename(file).match?(DOC_FILE)
    end

    def template_match(message) = WEB_TEMPLATES.lazy.filter_map { |template| message.match(template) }.first
  end
end
