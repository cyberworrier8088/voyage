# frozen_string_literal: true

module Reviews
  # Measures actual past wait times (ship -> verdict, across recent decided
  # submissions), not a promised SLA. Renders nothing rather than a guess
  # until MINIMUM samples exist. Uses median, not mean, so one outlier
  # (e.g. sat over a holiday) can't skew it.
  class Pace
    SAMPLE = 25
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

    # Includes deleted submissions: a decided-then-pulled one still tells you
    # how long the deciding took, and dropping it would bias toward survivors.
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

    # Counted by shipped_at, not id, since a reship goes to the back of the
    # queue and the queue is ordered the same way.
    def ahead
      return nil unless project.submitted? && project.shipped_at.present?

      Project.awaiting_review.where(shipped_at: ...project.shipped_at).count
    end
  end
end
