# frozen_string_literal: true

# 404 rather than 403 for a devlog on a hidden project: whether it exists is not the requester's business.
module PublicDevlogs
  extend ActiveSupport::Concern

  private

  def set_devlog
    @devlog = Devlog.includes(project: :user).find_by(id: params[:devlog_id])
    raise ActionController::RoutingError, "Not Found" unless @devlog&.project&.publicly_viewable?
  end

  def devlog_page(anchor = nil)
    project_path(@devlog.project, anchor: anchor || helpers.dom_id(@devlog))
  end

  def back_to_devlog(anchor = nil, **options)
    anchor ||= helpers.dom_id(@devlog)
    back = url_from(request.referer)
    redirect_to back ? "#{back.split('#').first}##{anchor}" : devlog_page(anchor), **options
  end
end
