# frozen_string_literal: true

require "test_helper"

class SignupStepCountsTest < ActionDispatch::IntegrationTest
  # 02:00 UTC is still 5 October in New York, the day the stats page files it under.
  NOW = Time.utc(2026, 10, 6, 2)

  setup { travel_to NOW }
  teardown { travel_back }

  test "a signed-out visitor is counted once per step, under the source that brought them" do
    get root_path(utm_source: "hcannounce")
    assert_select "[data-controller~=landing-visit][data-landing-visit-url-value=?]", landing_visit_path
    walk_to_sign_in
    assert_select "form[action=?]", auth_request_path(provider: :hack_club)
    save_body("sign_in_form")
    walk_to_sign_in

    assert_equal SignupStepCount::KEYS.map { |key| [ Date.new(2026, 10, 5), key, "hcannounce", 1 ] },
                 SignupStepCount.order(:id).pluck(:on, :key, :utm_source, :visitors)

    open_session do |other|
      other.post landing_visit_path
      other.post start_onboarding_path, params: { email: "not an email" }
    end
    assert_equal({ [ "landing_viewed", "hcannounce" ] => 1, [ "landing_viewed", "" ] => 1 },
                 SignupStepCount.where(key: "landing_viewed").pluck(:key, :utm_source, :visitors).to_h { [ [ it[0], it[1] ], it[2] ] })
    assert_equal 1, SignupStepCount.find_by(key: "email_entered").visitors
  end

  test "a signed-in member is not counted" do
    sign_in_as(create_newcomer)

    get root_path
    assert_select "[data-controller~=landing-visit]", count: 0
    post landing_visit_path
    assert_response :no_content
    patch onboarding_path(step: "character"), params: { user: { experience_level: "beginner" } }

    assert_equal 0, SignupStepCount.count
  end

  private

  def walk_to_sign_in
    post landing_visit_path
    assert_response :no_content
    post start_onboarding_path, params: { email: "maker@example.com" }
    patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }
    patch onboarding_path(step: "character"), params: { user: { experience_level: "beginner" } }
    post accept_onboarding_path(step: "first_project")
    get onboarding_path(step: "first_project")
    assert_response :success
  end

  def save_body(name)
    dir = Rails.root.join("tmp/screenshots")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("signup_step_counts_#{name}.html"), response.body)
  end
end
