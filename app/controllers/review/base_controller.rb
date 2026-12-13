# frozen_string_literal: true

module Review
  class BaseController < ApplicationController
    before_action :require_reviewer!
    layout "admin"

    QUEUE_PARAMS = %i[list q type platform ship sort group mine page].freeze
    SHIPS = %w[first reship].freeze
    SORTS = %w[oldest newest most_hours fewest_hours].freeze
    GROUPS = %w[type ship].freeze

    helper_method :review_queue_params

    private

    def review_project = Project.not_draft.find(params[:project_id])

    # The queue view a reviewer came from, carried through project links and back again.
    def review_queue_params = params.permit(*QUEUE_PARAMS).to_h.compact_blank

    def queue_ids
      waiting = tag_filtered(Project.awaiting_review).where.not(user: current_user).claimable_by(current_user)
      arranged(waiting).pluck(:id)
    end

    # The project after `current` in the reviewer's queue order, wrapping round to the start.
    # Pass `ids` read before `current` left the queue, or `current`'s place is lost.
    def next_in_queue(after:, ids: queue_ids)
      at = ids.index(after.id)
      ordered = at ? ids[(at + 1)..] + ids[...at] : ids
      Project.find_by(id: (ordered - [ after.id ]).first)
    end

    # With no sort chosen each list keeps its own order, under the grouping if any.
    def arranged(relation, after_group: nil)
      return relation unless @sort || @group || after_group

      orders = [ group_order, after_group, sort_order ].compact
      orders += relation.order_values unless @sort
      relation.reorder(*orders, :id)
    end

    def group_order
      case @group
      when "type" then Arel.sql("projects.project_type ASC NULLS LAST")
      when "ship" then Arel.sql("#{Project.reship_sql} ASC")
      end
    end

    def sort_order
      case @sort
      when "oldest" then Arel.sql("projects.shipped_at ASC NULLS LAST")
      when "newest" then Arel.sql("projects.shipped_at DESC NULLS LAST")
      when "most_hours" then Arel.sql("#{Project::COUNTED_SECONDS_SQL} DESC")
      when "fewest_hours" then Arel.sql("#{Project::COUNTED_SECONDS_SQL} ASC")
      end
    end

    def tag_filtered(relation)
      @sort = params[:sort].presence_in(SORTS)
      @group = params[:group].presence_in(GROUPS)
      @type_filter = params[:type].presence_in(Project.project_types.keys)
      @platform_filter = params[:platform].presence_in(Project::PLATFORMS.keys)
      @ship_filter = params[:ship].presence_in(SHIPS)
      @query = params[:q].to_s.strip.presence

      relation = relation.where(project_type: @type_filter) if @type_filter
      relation = relation.where("? = ANY (projects.platforms)", @platform_filter) if @platform_filter
      relation = relation.public_send(@ship_filter == "reship" ? :reshipped : :first_shipped) if @ship_filter
      relation = relation.matching(search_term(@query)) if @query
      relation
    end
  end
end
