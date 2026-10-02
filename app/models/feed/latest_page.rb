# frozen_string_literal: true

module Feed
  # Newest first, paged by cursor so devlogs posted mid-scroll can't shift later pages.
  class LatestPage
    PER = 20
    PER_PROJECT = 2
    BATCH = 60
    MAX_BATCHES = 5

    attr_reader :devlogs, :next_cursor

    # `per_project: nil` shows every devlog, for a list the viewer chose to follow.
    def initialize(scope, cursor: nil, per: PER, per_project: PER_PROJECT)
      @scope = scope.reorder(created_at: :desc, id: :desc)
      @per = per
      @per_project = per_project
      @devlogs = []
      @next_cursor = nil
      load(Cursor.parse(cursor))
    end

    private

    attr_reader :scope, :per, :per_project

    # Devlogs past a project's quota are skipped for good, so one prolific project can't fill a page.
    # A short page ends at MAX_BATCHES and the next one carries on from where it stopped.
    def load(after)
      shown = Hash.new(0)
      MAX_BATCHES.times do
        batch = after_cursor(after).limit(BATCH).to_a
        batch.each do |devlog|
          after = Cursor.new(devlog.created_at, devlog.id)
          next if per_project && shown[devlog.project_id] >= per_project

          shown[devlog.project_id] += 1
          @devlogs << devlog
          break if @devlogs.size == per
        end
        break if @devlogs.size == per || batch.size < BATCH
      end
      @next_cursor = after.to_param if after && after_cursor(after).exists?
    end

    def after_cursor(cursor)
      return scope unless cursor

      scope.where("devlogs.created_at < :at OR (devlogs.created_at = :at AND devlogs.id < :id)",
                  at: cursor.at, id: cursor.id)
    end

    Cursor = Struct.new(:at, :id) do
      def self.parse(param)
        micros, id = param.to_s.split("-", 2)
        return unless micros&.match?(/\A\d+\z/) && id&.match?(/\A\d+\z/)

        new(Time.zone.at(0, micros.to_i, :usec), id.to_i)
      end

      def to_param = "#{(at.to_r * 1_000_000).to_i}-#{id}"
    end
  end
end
