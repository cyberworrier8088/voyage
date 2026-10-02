# frozen_string_literal: true

module Feed
  # The week's most liked and commented devlogs, with a builder's first devlog every few cards.
  # Everything is counted as of `as_of`, so the order holds still while someone pages through it.
  class PopularPage
    PER = 20
    WINDOW = 7.days
    PER_PROJECT = 2
    NEW_BUILDER_EVERY = 4
    AGE_EXPONENT = 0.5

    attr_reader :devlogs, :as_of, :page

    def initialize(scope, as_of:, page:, per: PER)
      @scope = scope.where(created_at: (as_of - WINDOW)..as_of)
      @as_of = as_of
      @per = per
      @page = [ page.to_i, 1 ].max
      ids = ordered_ids
      @more = ids.size > @page * per
      page_ids = ids.slice((@page - 1) * per, per) || []
      by_id = Devlog.where(id: page_ids).index_by(&:id)
      @devlogs = page_ids.filter_map { |id| by_id[id] }
    end

    def more? = @more

    private

    attr_reader :scope, :per

    def ordered_ids
      popular = popular_ids
      newcomers = new_builder_ids - popular
      merged = []
      until popular.empty? && newcomers.empty?
        newcomer_slot = ((merged.size + 1) % NEW_BUILDER_EVERY).zero?
        take_newcomer = (newcomer_slot && newcomers.any?) || popular.empty?
        merged << (take_newcomer ? newcomers.shift : popular.shift)
      end
      merged
    end

    def popular_ids
      engaged = scope.select("devlogs.id, devlogs.project_id, devlogs.created_at, #{engagement_sql} AS engagement")
      scored = Devlog.from(engaged, :devlogs).where("engagement > 0")
                     .select("devlogs.id, devlogs.project_id, devlogs.created_at, #{score_sql} AS score")
      ranked = Devlog.from(scored, :devlogs).select(
        "devlogs.id, devlogs.created_at, score, ROW_NUMBER() OVER (PARTITION BY devlogs.project_id " \
        "ORDER BY score DESC, devlogs.created_at DESC, devlogs.id DESC) AS project_rank"
      )
      Devlog.from(ranked, :devlogs).where("project_rank <= ?", PER_PROJECT)
            .order(Arel.sql("score DESC, devlogs.created_at DESC, devlogs.id DESC")).pluck(:id)
    end

    # Log-scaled so one viral devlog can't hold the top for the whole week.
    def score_sql
      Devlog.sanitize_sql_array([
        "LN(1 + engagement) / POWER(EXTRACT(EPOCH FROM (CAST(? AS timestamp) - devlogs.created_at)) / 3600 + 2, ?)",
        as_of, AGE_EXPONENT
      ])
    end

    # Each member's first devlog ever, least noticed first.
    def new_builder_ids
      firsts = scope.where("NOT EXISTS (SELECT 1 FROM devlogs earlier WHERE earlier.user_id = devlogs.user_id " \
                           "AND (earlier.created_at, earlier.id) < (devlogs.created_at, devlogs.id))")
                    .select("devlogs.id, devlogs.created_at, #{engagement_sql} AS engagement")
      Devlog.from(firsts, :devlogs)
            .order(Arel.sql("engagement ASC, devlogs.created_at DESC, devlogs.id DESC")).pluck(:id)
    end

    # The owner's own replies don't count, or talking to yourself would push a devlog up.
    def engagement_sql
      Devlog.sanitize_sql_array([ <<~SQL.squish, as_of, as_of ])
        ((SELECT COUNT(*) FROM likes WHERE likes.likeable_type = 'Devlog'
            AND likes.likeable_id = devlogs.id AND likes.created_at <= ?)
         + 2 * (SELECT COUNT(*) FROM devlog_comments WHERE devlog_comments.devlog_id = devlogs.id
            AND devlog_comments.author_id <> devlogs.user_id AND devlog_comments.created_at <= ?))
      SQL
    end
  end
end
