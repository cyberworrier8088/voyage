# frozen_string_literal: true

module Admin
  class CampaignsController < BaseController
    before_action :set_campaign, only: %i[show edit update destroy publish unpublish release_reward]
    helper_method :prize_items

    # One campaign per region, so the index is the map's regions, each opening its own campaign.
    def index
      @campaigns = Campaign.includes(:steps).index_by(&:region_id)
    end

    def show
      @enrollment_counts = @campaign.enrollments.group(:status).count
      @rewards_in_review = @campaign.enrollments.where.not(reward_review_at: nil).includes(:user).order(:reward_review_at)
    end

    def release_reward
      enrollment = @campaign.enrollments.where.not(reward_review_at: nil).find(params[:enrollment_id])
      Campaigns::Progress.release_reviewed_reward!(enrollment)
      AdminAction.record(actor: current_user, target: enrollment.user, action: "campaign.reward_released",
                         changes: { "campaign_id" => @campaign.id })
      redirect_to admin_campaign_path(@campaign), notice: "Reward released to #{enrollment.user.display_name}."
    end

    def new
      existing = Campaign.find_by(region_id: params[:region_id])
      return redirect_to edit_admin_campaign_path(existing) if existing

      @campaign = Campaign.new(region_id: params[:region_id])
      redirect_to admin_campaigns_path, alert: "Pick a region first." if @campaign.region.nil?
    end

    def create
      @campaign = Campaign.new(campaign_params)

      saved = Campaign.transaction { (@campaign.save && save_reward_item) || raise(ActiveRecord::Rollback) }
      if saved
        AdminAction.record(actor: current_user, target: @campaign, action: "campaign.created", changes: reward_changes)
        redirect_to edit_admin_campaign_path(@campaign), notice: "Campaign created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      saved = Campaign.transaction { (@campaign.update(campaign_params) && save_reward_item) || raise(ActiveRecord::Rollback) }
      if saved
        AdminAction.record(actor: current_user, target: @campaign, action: "campaign.updated", changes: reward_changes)
        redirect_to edit_admin_campaign_path(@campaign), notice: "Campaign saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @campaign.enrollments.any?
        return redirect_to admin_campaign_path(@campaign),
                           alert: "People have started this campaign. Unpublish it instead of removing it."
      end

      @campaign.destroy!
      # Target is the actor because the campaign row is gone; the title names it.
      AdminAction.record(actor: current_user, target: current_user,
                         action: "campaign.destroyed",
                         changes: { "title" => { "from" => @campaign.title, "to" => nil } })
      redirect_to admin_campaigns_path, status: :see_other, notice: "Campaign removed."
    end

    def publish
      if @campaign.publish!
        AdminAction.record(actor: current_user, target: @campaign, action: "campaign.published")
        redirect_to admin_campaign_path(@campaign), notice: "Published."
      else
        redirect_to admin_campaign_path(@campaign),
                    alert: @campaign.errors.full_messages.to_sentence
      end
    end

    def unpublish
      @campaign.unpublish!
      AdminAction.record(actor: current_user, target: @campaign, action: "campaign.unpublished")
      redirect_to admin_campaign_path(@campaign),
                  notice: "Unpublished."
    end

    private

    def prize_items = @prize_items ||= ShopItem.live.campaign_only.order(:name).to_a

    def set_campaign = @campaign = Campaign.find(params[:id])

    def save_reward_item
      @campaign.save_reward_item!
      true
    rescue ActiveRecord::RecordInvalid => error
      error.record.errors.full_messages.each { |m| @campaign.errors.add(:base, "Merch: #{m}") }
      false
    end

    def reward_changes
      changes = AdminAction.diff(@campaign, %w[gem_reward])
      @campaign.steps.each do |step|
        step_changes = AdminAction.diff(step, %w[gems])
        changes["step #{step.position}"] = step_changes if step_changes.any?
      end
      changes
    end

    def campaign_params
      params.expect(campaign: [ :region_id, :title, :description, :lore, :lore_finish, :npc_name, :npc_portrait,
                                :gem_reward, :badge_name, :badge_glyph, :badge_rarity, :reward_sticker,
                                :merch_name, :merch_description, :merch_image,
                                :merch_fulfilment_instructions,
                                { paths_attributes: [ [ :id, :key, :position, :name, :description, :npc_name,
                                                        :npc_portrait, :_destroy ] ],
                                  steps_attributes: [ step_fields ] } ])
    end

    def step_fields
      fields = %i[id position kind requirement min_members min_hours arcade_game arcade_variant arcade_target
                  descriptor lore_after path_key prize prize_item_id _destroy]
      current_user.super_admin? ? fields + %i[gems] : fields
    end
  end
end
