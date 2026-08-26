# frozen_string_literal: true

module Admin
  class UsersController < BaseController
    # Keyed by admin rather than by IP: the list carries every account in the
    # programme, and a session somebody else is holding is the case this bounds.
    # Well above what reading the page and searching it takes.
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
        # The list prints display_name, which prefers the character name, so
        # the search has to cover it (and the username) or a row the admin
        # can read is a row they cannot find.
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
      # Capped rather than paged: this page is a dossier, and the queue at
      # /admin/shop/orders is where orders are actually worked.
      @orders = @user.shop_orders.newest_first.includes(:shop_item).limit(10)
    end

    def edit
    end

    # Suspension is a status change with a sentence, not an attribute on the
    # form: it is recorded as its own admin action and is reversible.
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
      # Through `rename!` rather than a plain assignment, so a forced rename
      # keeps the old address resolving exactly like a voluntary one. A public
      # page belonging to a minor has to be fixable without a console, and
      # breaking every link that has already been shared is not a fix.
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

    # `hackatime_start_on` is here, and deliberately nowhere in the
    # participant-facing controllers: the counting window is an admin
    # decision. Blank clears the override so the user falls back to the
    # program-wide default.
    def user_params
      # `verification_status` is deliberately absent: it is the identity vault's
      # answer about a real person's age and documents, and an admin editing it
      # here would be overwriting the only record of what was actually checked.
      # `aged_out` is the override that exists instead, and it belongs to
      # Voyage rather than to the vault.
      permitted = params.expect(user: [ :name, :email, :slack_id, :aged_out,
                                        :ysws_eligible, :role, :hackatime_start_on,
                                        :hackatime_user_id, :username, :profile_public ])

      # `key?` and not just `blank?`: a PATCH that never mentions the start
      # date must leave it alone. Blanking it on every partial update would
      # silently wipe a deliberate per-user override.
      if permitted.key?(:hackatime_start_on) && permitted[:hackatime_start_on].blank?
        permitted[:hackatime_start_on] = nil
      end

      guard_role(permitted)
    end

    # Roles are the one thing on this form an ordinary admin cannot touch, and
    # the check is here rather than in the view: hiding the select is a
    # courtesy, dropping the parameter is the actual rule.
    #
    # The second half of it protects the last super admin. Only a super admin
    # can appoint one, so demoting the last one locks the power to appoint out
    # of the program permanently, and no amount of database access short of a
    # console gets it back.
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
