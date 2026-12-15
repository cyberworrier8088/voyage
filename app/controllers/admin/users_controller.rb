# frozen_string_literal: true

module Admin
  class UsersController < BaseController
    throttle to: 120, within: 1.minute, only: %i[index], by: -> { current_user.id },
             with: -> { head :too_many_requests }

    before_action :set_user, only: %i[show edit update suspend unsuspend disable_drops enable_drops
                                      override_hackatime_ban clear_hackatime_ban_override staff_note message]
    before_action :refuse_admin_target, only: %i[override_hackatime_ban clear_hackatime_ban_override]
    before_action :refuse_other_admin, only: %i[update]

    BULK_MESSAGE_LIMIT = 1_000

    def index
      users = filtered_users.left_joins(:projects)
                            .select("users.*, COUNT(projects.id) AS projects_count").with_spendable_coins
                            .group("users.id")
                            .order(created_at: :desc)
      @users = paginate(users, per: 50)
      @bulk_count = filtered_users.where.not(id: current_user.id).count if bulk_filtered?
    end

    def bulk_message
      text = params[:message].to_s.strip
      back = admin_users_path(params.permit(:filter, :q).to_h.compact_blank)
      return redirect_to back, alert: "Filter or search first to choose who gets the message." unless bulk_filtered?
      return redirect_to back, alert: "Write a message first." if text.empty?
      return redirect_to back, alert: "Keep it under 2,000 characters." if text.length > 2_000

      ids = filtered_users.where.not(id: current_user.id).pluck(:id)
      if ids.size > BULK_MESSAGE_LIMIT
        return redirect_to back, alert: "That's #{ids.size} people. Narrow it to #{BULK_MESSAGE_LIMIT} or fewer."
      end
      return redirect_to back, alert: "Nobody matches." if ids.empty?

      BulkStaffMessageJob.perform_later(user_ids: ids, text: text, from_id: current_user.id)
      AdminAction.record(actor: current_user, target: current_user, action: "users.messaged",
                         changes: { "message" => text, "recipients" => ids.size,
                                    "filters" => params.permit(:filter, :q).to_h.compact_blank })
      redirect_to back, notice: "Sending to #{ids.size} #{'person'.pluralize(ids.size)}."
    end

    def show
      @projects = paginate(@user.projects.newest_first.includes(:hackatime_links),
                           per: 12)
      @orders = @user.shop_orders.newest_first.includes(:shop_item).limit(10)
      @sticker_grants = @user.sticker_grants.order(:created_at)
      @grantable_stickers = Stickers.special.reject { |entry| @sticker_grants.any? { it.key == entry.key } }
      @staff_actions = AdminAction.where(target: @user).newest_first.includes(:actor, :target).limit(5)
      return unless current_user.super_admin?

      @adjustments = @user.ledger_entries.granted.newest_first.includes(:actor).limit(5)
    end

    def edit
    end

    def suspend
      reason = params[:reason].to_s.strip
      return redirect_to admin_user_path(@user), alert: "Enter a reason to suspend this account." if reason.empty?
      return redirect_to admin_user_path(@user), alert: "You can't suspend your own account." if @user == current_user
      if @user.admin? && !current_user.super_admin?
        return redirect_to admin_user_path(@user), alert: "Only a super admin can suspend another admin."
      end

      @user.suspend!(reason: reason)
      AdminAction.record(actor: current_user, target: @user, action: "user.suspended", changes: { "reason" => reason })
      redirect_to admin_user_path(@user), notice: "Account suspended."
    end

    def unsuspend
      if @user.admin? && !current_user.super_admin?
        return redirect_to admin_user_path(@user), alert: "Only a super admin can lift another admin's suspension."
      end

      unless @user.unsuspend!(actor: current_user)
        return redirect_to admin_user_path(@user), alert: "This account isn't suspended."
      end

      AdminAction.record(actor: current_user, target: @user, action: "user.unsuspended")
      redirect_to admin_user_path(@user), notice: "Suspension lifted."
    end

    def disable_drops
      @user.update_column(:slack_drops_disabled_at, Time.current)
      AdminAction.record(actor: current_user, target: @user, action: "user.drops_disabled")
      redirect_to admin_user_path(@user), notice: "Slack drops disabled."
    end

    def enable_drops
      @user.update_column(:slack_drops_disabled_at, nil)
      AdminAction.record(actor: current_user, target: @user, action: "user.drops_enabled")
      redirect_to admin_user_path(@user), notice: "Slack drops enabled."
    end

    def override_hackatime_ban
      @user.override_hackatime_ban!
      AdminAction.record(actor: current_user, target: @user, action: "user.hackatime_ban_overridden")
      @user.release_restriction_holds!(actor: current_user, announce: true)
      redirect_to admin_user_path(@user), notice: "Hackatime ban overridden."
    end

    def clear_hackatime_ban_override
      @user.clear_hackatime_ban_override!
      AdminAction.record(actor: current_user, target: @user, action: "user.hackatime_ban_override_cleared")
      redirect_to admin_user_path(@user), notice: "Override removed."
    end

    def staff_note
      note = params[:staff_note].to_s.strip.presence
      if note && note.length > 2_000
        return redirect_to admin_user_path(@user), alert: "Keep the note under 2,000 characters."
      end

      previous = @user.staff_note
      if note != previous
        @user.update_column(:staff_note, note)
        AdminAction.record(actor: current_user, target: @user, action: "user.note_changed",
                           changes: { "staff_note" => [ previous, note ] })
      end
      redirect_to admin_user_path(@user), notice: "Note saved."
    end

    def message
      text = params[:message].to_s.strip
      return redirect_to admin_user_path(@user), alert: "Write a message first." if text.empty?
      return redirect_to admin_user_path(@user), alert: "Keep it under 2,000 characters." if text.length > 2_000

      Notices.staff_message(@user, text: text, from: current_user)
      AdminAction.record(actor: current_user, target: @user, action: "user.messaged", changes: { "message" => text })
      redirect_to admin_user_path(@user), notice: "Message sent."
    end

    def update
      saved = User.transaction do
        permitted = user_params
        name = permitted.delete(:username)
        renaming = name.present? && Usernames.normalize(name) != @user.username

        @user.assign_attributes(permitted)
        renaming ? @user.rename!(name, cooldown: false) : @user.save
      end

      if saved
        @user.sync_identity_notice!
        redirect_to admin_user_path(@user), notice: "User updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    private

    FILTERS = {
      "admins" => -> { merge(User.admins) },
      "reviewers" => -> { merge(User.reviewers) },
      "staff" => -> { where.not(role: :participant) },
      "connected" => -> { where.not(hackatime_access_token: nil) },
      "hackatime_banned" => -> { where(hackatime_trust_level: User::HACKATIME_BANNED_LEVEL) },
      "unverified" => -> { where(ysws_eligible: false).where("users.verification_status IS DISTINCT FROM 'verified'") },
      "suspended" => -> { where.not(suspended_at: nil) },
      "in_debt" => -> { merge(User.in_debt) }
    }.freeze

    def filtered_users
      users = User.all
      users = users.instance_exec(&FILTERS[params[:filter]]) if FILTERS.key?(params[:filter])
      return users if params[:q].blank?

      users.where(
        "users.email ILIKE :t OR users.name ILIKE :t OR users.username ILIKE :t OR " \
        "users.slack_id ILIKE :t OR users.hca_id ILIKE :t",
        t: search_term(params[:q])
      )
    end

    def bulk_filtered? = FILTERS.key?(params[:filter]) || params[:q].present?

    def set_user
      @user = User.find(params[:id])
      raise ActiveRecord::RecordNotFound if @user.super_admin? && !current_user.super_admin?
    end

    # Includes the admin's own account, so no admin can lift their own Hackatime ban.
    def refuse_admin_target
      return unless @user.admin? && !current_user.super_admin?

      redirect_to admin_user_path(@user), alert: "Only a super admin can override or clear a Hackatime ban on an admin account."
    end

    def refuse_other_admin
      return unless @user.admin? && @user != current_user && !current_user.super_admin?

      redirect_to admin_user_path(@user), alert: "Only a super admin can edit another admin's account details."
    end

    # `verification_status`, `ysws_eligible` and `slack_id` come from Hack Club Auth and `hackatime_user_id`
    # from the Hackatime handshake; none is editable here, since each one redirects a payout.
    def user_params
      permitted = params.expect(user: [ :name, :email, :aged_out, :ship_override, :last_name_override, :role,
                                        :hackatime_start_on, :username ])

      if permitted.key?(:hackatime_start_on) && permitted[:hackatime_start_on].blank?
        permitted[:hackatime_start_on] = nil
      end
      # These change what an account can be paid or shipped, so an admin can't set them on themselves.
      if @user == current_user && !current_user.super_admin?
        permitted = permitted.except(:aged_out, :ship_override, :last_name_override, :hackatime_start_on)
      end

      guard_role(permitted)
    end

    # Enforced here, not just by hiding the select in the view: dropping the param is the actual rule.
    def guard_role(permitted)
      return permitted.except(:role) unless permitted.key?(:role)

      role = permitted[:role].to_s

      unless current_user.can_assign_roles?
        flash[:alert] = "Only a super admin can change someone's role."
        return permitted.except(:role)
      end

      if @user.super_admin? && role != "super_admin" && last_super_admin?
        flash[:alert] = "You can't demote the last super admin."
        return permitted.except(:role)
      end

      permitted
    end

    # Counted under a lock on every super admin row inside the update's transaction, so two demotions at once can't both pass.
    def last_super_admin? = User.role_super_admin.lock.pluck(:id).size <= 1
  end
end
