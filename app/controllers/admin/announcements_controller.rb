# frozen_string_literal: true

module Admin
  class AnnouncementsController < BaseController
    LOGGED_FIELDS = %w[title published published_at].freeze

    before_action :set_announcement, only: %i[edit update destroy]

    def index
      @announcements = paginate(Announcement.order(Arel.sql("published_at DESC NULLS FIRST"), id: :desc)
                                            .includes(:created_by), per: 50)
    end

    def new
      @announcement = Announcement.new
    end

    def create
      @announcement = Announcement.new(announcement_params.merge(created_by: current_user))
      @announcement.images.attach(image_params)

      if @announcement.save
        AdminAction.record(actor: current_user, target: @announcement, action: "announcement.created")
        redirect_to edit_admin_announcement_path(@announcement), notice: saved_notice
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      @announcement.assign_attributes(announcement_params)
      @announcement.images.attach(image_params)

      if @announcement.save
        AdminAction.record(actor: current_user, target: @announcement, action: "announcement.updated",
                           changes: AdminAction.diff(@announcement, LOGGED_FIELDS))
        redirect_to edit_admin_announcement_path(@announcement), notice: saved_notice
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @announcement.destroy!
      AdminAction.record(actor: current_user, target: current_user, action: "announcement.destroyed",
                         changes: { "title" => { "from" => @announcement.title, "to" => nil } })
      redirect_to admin_announcements_path, status: :see_other, notice: "#{@announcement.title} removed."
    end

    private

    def set_announcement = @announcement = Announcement.find(params[:id])

    def saved_notice = "#{@announcement.title} saved#{" as a draft" if @announcement.draft?}."

    def announcement_params
      params.expect(announcement: [ :title, :body, :published ])
    end

    def image_params
      Array(params.dig(:announcement, :images)).compact_blank
    end
  end
end
