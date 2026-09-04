# frozen_string_literal: true

module Admin
  # Backs the Cmd+K palette: one query in, an HTML fragment of matching
  # users, projects and orders out.
  class PaletteController < BaseController
    throttle to: 120, within: 1.minute, by: -> { current_user.id },
             with: -> { head :too_many_requests }

    LIMIT = 5

    def show
      @users, @projects, @orders = search(params[:q].to_s.strip)
      render layout: false
    end

    private

    def search(q)
      # 18 digits keeps the cast inside bigint range.
      return search_id(q) if q.match?(/\A\d{1,18}\z/)
      return [ Array(User.find_by(slack_id: q)), [], [] ] if q.match?(/\AU[A-Z0-9]{6,}\z/)
      return [ [], [], [] ] if q.length < 2

      search_text(search_term(q))
    end

    def search_id(q)
      [ Array(User.find_by(id: q)),
        Array(Project.including_deleted.find_by(id: q)),
        Array(ShopOrder.includes(:user).find_by(id: q)) ]
    end

    def search_text(t)
      [ User.where("username ILIKE :t OR name ILIKE :t OR email ILIKE :t OR " \
                   "slack_id ILIKE :t OR hca_id ILIKE :t", t: t)
            .order(id: :desc).limit(LIMIT),
        Project.including_deleted.where("title ILIKE ?", t)
               .includes(:user).order(id: :desc).limit(LIMIT),
        ShopOrder.where("item_name ILIKE ?", t)
                 .includes(:user).order(id: :desc).limit(LIMIT) ]
    end
  end
end
