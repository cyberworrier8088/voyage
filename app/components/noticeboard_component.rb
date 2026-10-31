# frozen_string_literal: true

class NoticeboardComponent < Ui::BaseComponent
  LIMIT = 4

  Entry = Data.define(:id, :user, :sentence, :at, :project)

  # `granted` deliberately absent: an admin grant is between them and the recipient,
  # not for a public feed.
  PUBLIC_KINDS = %w[shipped reshipped approved devlogged onboarding_completed].freeze

  # No amount shown — earnings belong on the user's own sheet, not a public feed.
  SENTENCES = {
    "shipped" => "shipped something",
    "approved" => "had a submission approved",
    "devlogged" => "had a devlog approved",
    "reshipped" => "reshipped a project",
    "onboarding_completed" => "joined"
  }.freeze

  PROJECT_SENTENCES = {
    "shipped" => "shipped %s",
    "approved" => "had %s approved",
    "devlogged" => "had a devlog on %s approved",
    "reshipped" => "reshipped %s"
  }.freeze

  private

  def sentence(entry)
    return entry.sentence unless entry.project

    before, after = entry.sentence.split("%s", 2)
    safe_join([ before, link_to(entry.project.title, helpers.project_path(entry.project), class: "noticeboard__project"), after ])
  end

  def shown_project(entry)
    project = entry.source.is_a?(Devlog) ? entry.source.project : entry.source
    project if project.is_a?(Project) && project.publicly_viewable?
  end

  def entries
    @entries ||= (ledger_entries + level_ups).sort_by { |entry| [ entry.at, entry.id ] }.reverse.first(LIMIT)
  end

  def ledger_entries
    LedgerEntry.preload(:user, :source).where(kind: PUBLIC_KINDS)
               .joins(:user).merge(User.in_good_standing).newest_first.limit(LIMIT).map do |entry|
      project = shown_project(entry)
      sentence = (PROJECT_SENTENCES[entry.kind] if project) || SENTENCES.fetch(entry.kind, "did something")
      Entry.new(id: entry.id, user: entry.user, sentence: sentence, at: entry.created_at, project: project)
    end
  end

  def level_ups
    LevelUp.recent(limit: LIMIT, users: User.in_good_standing).map do |row|
      Entry.new(id: row.id, user: row.user, sentence: "reached level #{row.level}", at: row.at, project: nil)
    end
  end
end
