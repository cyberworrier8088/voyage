# frozen_string_literal: true

require "test_helper"

# The route exists only in development. Storage is set to R2 for every request,
# so one that gets past the admin check is still refused before anything is deleted.
class DevResetRouteTest < ActionDispatch::IntegrationTest
  test "a reset is refused to a visitor and a member, and to an admin while uploads are in R2" do
    member = create_user
    admin = create_user(admin: true)

    with_r2_storage do
      with_routing do |set|
        set.draw do
          root "home#show"
          match "/auth/hack_club/callback", to: "sessions#create", via: %i[get post]
          post "/dev/reset", to: "dev/database#reset"
        end

        assert_no_difference -> { User.count } do
          post "/dev/reset"
          assert_redirected_to root_path

          sign_in_as(member)
          post "/dev/reset"
          assert_response :not_found

          sign_in_as(admin)
          post "/dev/reset"
          assert_redirected_to root_path
          assert_equal "Refusing to reset while uploads are stored in R2.", flash[:alert]
        end
      end
    end
  end

  private

  def with_r2_storage
    config = Rails.configuration.active_storage
    was = config.service
    config.service = :r2
    yield
  ensure
    config.service = was
  end
end
