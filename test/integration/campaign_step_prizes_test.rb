# frozen_string_literal: true

require "test_helper"

class CampaignStepPrizesTest < ActionDispatch::IntegrationTest
  setup do
    @sticker = Stickers.special.first
    @patch = ShopItem.create!(name: "Kiverian patch", status: :campaign_only, fulfilment_instructions: "Mail from HQ.")
    @patch.image.attach(screenshot_upload)
    @patch.save!
    @campaign = create_published_campaign
    @first, @second = @campaign.steps.to_a
    @second.update!(position: 3)
    @prize = @campaign.steps.create!(position: 2, kind: :prize, prize_item: @patch, prize: "sticker:#{@sticker.key}")
  end

  test "an admin links a campaign-only item to a prize node and it stays out of the shop" do
    assert_equal "Kiverian patch and #{@sticker.name} sticker (journal)", @prize.descriptor

    admin = create_user(admin: true, username: "warden")
    sign_in_as admin
    get edit_admin_campaign_path(@campaign)
    assert_response :success
    assert_select ".trail-step--prize select[name*='[prize_item_id]'] option[selected][value=?]", @patch.id.to_s
    assert_select "select[name*='[prize]'] optgroup[label='Stickers'] option[value=?]", "sticker:#{@sticker.key}"
    assert_select "button[title='Add prize']", minimum: 2
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/admin_step_prize_select.html"), response.body)

    listed = ShopItem.create!(name: "Listed sticker sheet", status: :active)
    assert_equal false, @prize.update(prize_item: listed)
    assert_includes @prize.errors.full_messages.to_sentence, "campaign-only"
    assert_equal false, @first.update(prize_item: @patch)
    empty = @campaign.steps.build(position: 4, kind: :prize)
    assert_equal false, empty.valid?

    sign_in_as create_user(username: "bramric")
    get shop_path
    assert_response :success
    assert_no_match "Kiverian patch", response.body
  end

  test "finishing the step before a prize node collects it, and the member claims it once" do
    user = create_user(username: "bramric", country: "germany", address_line_1: "Marktplatz 1", city: "Bremen",
                       postal_code: "28195", address_first_name: "Bram", address_last_name: "Ric")
    sign_in_as user
    CampaignEnrollment.start!(user: user, campaign: @campaign)
    create_released_project(user: user)
    enrollment = user.campaign_enrollments.sole
    completion = enrollment.step_completions.find_by!(campaign_step: @prize)
    assert completion.reward_pending?
    assert_equal @second, enrollment.current_step
    assert user.sticker_grants.exists?(key: @sticker.key)

    get map_region_path(@campaign.region_id)
    assert_select "form[action=?]", claim_campaign_step_prize_path(completion)
    assert_select ".campaign-scene__card--ready", text: /Kiverian patch/
    assert_select ".campaign-scene__status", text: "Ready to claim"
    File.write(Rails.root.join("tmp/screenshots/campaign_step_prize_claim.html"), response.body)

    post claim_campaign_step_prize_path(completion), params: { user_note: "Green please" }
    assert_redirected_to map_region_path(@campaign.region_id)
    order = completion.reload.reward_order
    assert_equal @patch, order.shop_item
    assert_equal 0, order.total_coins
    assert_equal "Green please", order.user_note

    post claim_campaign_step_prize_path(completion)
    assert_equal 1, ShopOrder.count
    get map_region_path(@campaign.region_id)
    assert_select "form[action=?]", claim_campaign_step_prize_path(completion), count: 0
  end

  test "a prize node left empty when steps stopped paying coins is passed without a prize message" do
    @prize.update_columns(prize_item_id: nil, prize: nil, descriptor: "Brass frame and 5 coins")
    user = create_user(username: "bramric")
    enrollment = CampaignEnrollment.start!(user: user, campaign: @campaign)
    enrollment.step_completions.create!(campaign_step: @first)

    lines = Campaigns::Progress.collect_prizes!(enrollment.reload)

    assert enrollment.done?(@prize)
    assert_equal @second, enrollment.current_step
    assert_empty lines
  end

  test "a prize node at the end is collected before the campaign completes" do
    @prize.update!(position: 4)
    user = create_user(username: "bramric")
    CampaignEnrollment.start!(user: user, campaign: @campaign)
    create_released_project(user: user)
    enrollment = user.campaign_enrollments.sole
    assert_not enrollment.done?(@prize)

    create_released_project(user: user)
    enrollment.reload
    assert enrollment.completed?
    assert enrollment.done?(@prize)
  end

  test "a prize node at the head of a path is collected when the member picks that path" do
    @prize.destroy!
    low = @campaign.paths.create!(name: "The low road", position: 1)
    high = @campaign.paths.create!(name: "The high road", position: 2)
    @campaign.steps.create!(position: 2, kind: :prize, prize_item: @patch, path: low)
    @campaign.steps.create!(position: 3, kind: :ship_project, descriptor: "Ship on the low road", path: low)
    @campaign.steps.create!(position: 4, kind: :ship_project, descriptor: "Ship on the high road", path: high)
    @second.update!(position: 5)
    user = create_user(username: "bramric")
    sign_in_as user
    post campaign_enrollments_path(campaign_id: @campaign.id)
    enrollment = user.campaign_enrollments.sole
    create_released_project(user: user)
    assert enrollment.reload.at_fork?

    post choose_path_campaign_enrollment_path(enrollment), params: { path_id: low.id }
    assert_equal "You found a prize on the trail: Kiverian patch. Claim it on the map.", flash[:notice]
    assert enrollment.reload.path_locked?
    assert_equal 1, enrollment.step_completions.joins(:campaign_step).where(campaign_steps: { kind: :prize }).count
  end

  test "removing a step while members are on the campaign names the step" do
    CampaignEnrollment.start!(user: create_user(username: "bramric"), campaign: @campaign)
    sign_in_as create_user(admin: true, username: "warden")
    patch admin_campaign_path(@campaign), params: {
      campaign: { steps_attributes: { "0" => { id: @prize.id, kind: "prize", _destroy: "1" } } }
    }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /Kiverian patch and #{@sticker.name} sticker \(journal\) can't be removed/
    File.write(Rails.root.join("tmp/screenshots/campaign_step_removal_blocked.html"), response.body)
    assert @prize.reload.persisted?
  end

  test "a declined prize can't be claimed, and nobody else can claim it" do
    user = create_user(username: "bramric")
    CampaignEnrollment.start!(user: user, campaign: @campaign)
    create_released_project(user: user)
    completion = user.campaign_enrollments.sole.step_completions.find_by!(campaign_step: @prize)

    sign_in_as create_user(username: "otherone")
    post claim_campaign_step_prize_path(completion)
    assert_response :not_found

    sign_in_as user
    post decline_campaign_step_prize_path(completion)
    post claim_campaign_step_prize_path(completion)
    assert completion.reload.reward_declined_at.present?
    assert_equal 0, ShopOrder.count
  end
end
