# frozen_string_literal: true

module Admin
  class UsersController < BaseController
    # Keyed by admin, not IP, so a shared session is what this bounds.
    throttle to: 120, within: 1.minute, only: %i[index], by: -> { current_user.id },
             with: -> { head :too_many_requests }

    before_action :set_user, only: %i[show edit update suspend unsuspend]

    def index
      users = User.left_joins(:projects)
                  .select("users.*, COUNT(projects.id) AS projects_count")
                  .group("users.id")
                  .order(created_at: :desc)

      users = users.merge(User.admins) if params[:filter] == "admins"
      users = users.merge(User.reviewers) if params[:filter] == "reviewers"
      users = users.where.not(hackatime_access_token: nil) if params[:filter] == "connected"

      if params[:q].present?
        # Search must cover character_name and username too, since
        # display_name (what's printed) prefers character name.
        users = users.where(
          "users.email ILIKE :t OR users.name ILIKE :t OR " \
          "users.character_name ILIKE :t OR users.username ILIKE :t OR " \
          "users.slack_id ILIKE :t OR users.hca_id ILIKE :t",
          t: search_term(params[:q])
        )
      end

      @users = paginate(users, per: 50)
    end

    def show
      @projects = @user.projects.newest_first.includes(:hackatime_links, screenshot_attachment: :blob)
      # Capped, not paged — orders are worked from /admin/shop/orders.
      @orders = @user.shop_orders.newest_first.includes(:shop_item).limit(10)
    end

    def edit
    end

    def suspend
      @user.suspend!
      AdminAction.record(actor: current_user, target: @user, action: "user.suspended")
      redirect_to admin_user_path(@user), notice: "Account suspended. Their page now says so."
    end

    def unsuspend
      @user.unsuspend!
      AdminAction.record(actor: current_user, target: @user, action: "user.unsuspended")
      redirect_to admin_user_path(@user), notice: "Suspension lifted."
    end

    def update
      permitted = user_params
      # `rename!`, not plain assignment, so an admin-forced rename keeps the
      # old address resolving, same as a voluntary rename.
      name = permitted.delete(:username)
      renaming = name.present? && Usernames.normalize(name) != @user.username

      @user.assign_attributes(permitted)

      if renaming ? @user.rename!(name) : @user.save
        redirect_to admin_user_path(@user), notice: "User updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    private

    def set_user = @user = User.find(params[:id])

    # `hackatime_start_on` (the counting window) is an admin decision, so it
    # lives only here, not on participant-facing controllers.
    def user_params
      # `verification_status` deliberately absent: it's the identity vault's
      # record of what was actually checked. `aged_out` is the override that
      # belongs here instead.
      permitted = params.expect(user: [ :name, :email, :slack_id, :aged_out,
                                        :ysws_eligible, :role, :hackatime_start_on,
                                        :hackatime_user_id, :username, :profile_public ])

      # `key?`, not `blank?`: a PATCH that never mentions the start date must
      # leave it alone rather than wiping a deliberate per-user override.
      if permitted.key?(:hackatime_start_on) && permitted[:hackatime_start_on].blank?
        permitted[:hackatime_start_on] = nil
      end

      guard_role(permitted)
    end

    # Enforced here, not just by hiding the select in the view: dropping the
    # param is the actual rule. Also blocks demoting the last super admin,
    # since only a super admin can appoint one and that power can't be
    # recovered without a console once it's gone.
    def guard_role(permitted)
      return permitted.except(:role) unless permitted.key?(:role)

      role = permitted[:role].to_s

      unless current_user.can_assign_roles?
        flash[:alert] = "Only a super admin can change someone's role."
        return permitted.except(:role)
      end

      if @user.super_admin? && role != "super_admin" && User.role_super_admin.count <= 1
        # Not flash.now: a successful update redirects, and flash.now would be
        # dropped before the next request could show it.
        flash[:alert] = "You cannot demote the last super admin."
        return permitted.except(:role)
      end

      permitted
    end
  end
end
