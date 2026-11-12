# frozen_string_literal: true

module Admin
  class AuditLogController < BaseController
    def index
      actions = AdminAction.newest_first.includes(:actor, :target)
      actions = actions.where(actor_id: params[:actor_id]) if params[:actor_id].present?
      actions = actions.where("action LIKE ?", "#{params[:group]}.%") if params[:group].in?(AuditLogHelper::GROUPS.keys)
      if params[:target_type].in?(AuditLogHelper::TARGET_TYPES) && params[:target_id].present?
        actions = actions.where(target_type: params[:target_type], target_id: params[:target_id])
      end

      @actors = User.where(id: AdminAction.select(:actor_id)).order(:name)
      @actions = paginate(actions, per: 50)
    end
  end
end
