# frozen_string_literal: true

module Admin
  class UsersController < BaseController
    before_action :set_user, only: %i[show edit update]

    def index
      @users = User.left_joins(:projects)
                   .select("users.*, COUNT(projects.id) AS projects_count")
                   .group("users.id")
                   .order(created_at: :desc)

      @users = @users.where(admin: true) if params[:filter] == "admins"
      @users = @users.where.not(hackatime_access_token: nil) if params[:filter] == "connected"

      if params[:q].present?
        term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%"
        @users = @users.where(
          "users.email LIKE :t OR users.name LIKE :t OR users.slack_id LIKE :t OR users.hca_id LIKE :t",
          t: term
        )
      end
    end

    def show
      @projects = @user.projects.newest_first.includes(:hackatime_links, screenshot_attachment: :blob)
    end

    def edit
    end

    def update
      if @user.update(user_params)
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
      permitted = params.expect(user: [ :name, :email, :slack_id, :verification_status,
                                        :ysws_eligible, :admin, :hackatime_start_on,
                                        :hackatime_user_id ])

      # `key?` and not just `blank?`: a PATCH that never mentions the start
      # date must leave it alone. Blanking it on every partial update would
      # silently wipe a deliberate per-user override.
      if permitted.key?(:hackatime_start_on) && permitted[:hackatime_start_on].blank?
        permitted[:hackatime_start_on] = nil
      end

      guard_last_admin(permitted)
    end

    # Removing your own admin flag when you are the only admin locks everyone
    # out of the panel permanently. Refuse.
    def guard_last_admin(permitted)
      demoting = permitted.key?(:admin) &&
                 !ActiveModel::Type::Boolean.new.cast(permitted[:admin]) &&
                 @user.admin?

      permitted.except(:admin).tap do |p|
        if demoting && User.admins.count <= 1
          # Not flash.now: a successful update redirects, and flash.now would
          # be dropped before the next request could show it.
          flash[:alert] = "You cannot remove the last admin."
        else
          p[:admin] = permitted[:admin] if permitted.key?(:admin)
        end
      end
    end
  end
end
