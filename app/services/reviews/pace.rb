# frozen_string_literal: true

module Reviews
  # How long the queue has actually been taking.
  #
  # "Roughly when" is the thing somebody waiting on a verdict most wants to
  # know, and it is also the easiest thing on the whole site to lie about.
  # There is no service-level promise anywhere in this program and nothing here
  # invents one: this measures what has already happened — the gap between
  # shipping and a verdict, across the last few decided submissions — and
  # refuses to answer at all until enough of them exist for a median to mean
  # anything. An unknown pace renders as nothing, not as a guess.
  #
  # A median and not a mean, because one submission that sat over a holiday
  # would drag an average into a number nobody has ever experienced.
  class Pace
    # Recent enough to describe how the panel is staffed now, wide enough that
    # one slow week does not become the whole answer.
    SAMPLE = 25
    # Below this a "typical" wait is one or two people's luck.
    MINIMUM = 5

    Result = Data.define(:typical_seconds, :ahead) do
      def known? = typical_seconds.present?
    end

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
    end

    def call = Result.new(typical_seconds: median_wait, ahead: ahead)

    private

    attr_reader :project

    # Taken-down submissions count: one that was decided and later pulled still
    # tells you how long the deciding took, and dropping them would quietly
    # bias the number towards whatever survives.
    def waits
      @waits ||= begin
        shipped = Project.including_deleted.reviewed.where.not(shipped_at: nil)
                         .order(shipped_at: :desc).limit(SAMPLE).pluck(:id, :shipped_at).to_h
        decided = ProjectEvent.where(project_id: shipped.keys, kind: [ :approved, :rejected ])
                              .group(:project_id).minimum(:created_at)

        decided.filter_map { |id, at| (at - shipped[id]).to_i if at > shipped[id] }.sort
      end
    end

    def median_wait
      return nil if waits.size < MINIMUM

      middle = waits.size / 2
      waits.size.odd? ? waits[middle] : (waits[middle - 1] + waits[middle]) / 2
    end

    # Only a question while this one is actually in the queue. Counted by
    # `shipped_at` and not by id, because a reship goes to the back of the line
    # and the queue is ordered the same way.
    def ahead
      return nil unless project.submitted? && project.shipped_at.present?

      Project.awaiting_review.where(shipped_at: ...project.shipped_at).count
    end
  end
end
