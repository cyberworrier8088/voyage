# frozen_string_literal: true

require "test_helper"

class StaleSessionSubmitTest < ActionDispatch::IntegrationTest
  setup { ActionController::Base.allow_forgery_protection = true }
  teardown { ActionController::Base.allow_forgery_protection = false }

  test "a form submitted after the session was reset is sent back to sign in, not a 422 page" do
    maker = create_user
    sign_in_as maker
    get new_project_path
    assert_response :success
    token = css_select("meta[name=csrf-token]").first["content"]

    delete sign_out_path, headers: { "X-CSRF-Token" => token }
    assert_redirected_to root_path

    post projects_path, params: { authenticity_token: token, project: { title: "Lantern", description: "Light" } }
    File.write(Rails.root.join("tmp/screenshots/stale-session-post.html"), response.body)
    assert_response :redirect
    follow_redirect!
    assert_match(/sign in/i, flash[:alert].to_s)
  end

  test "a stale form from a signed-in member goes back to its page with the reason" do
    maker = create_user
    sign_in_as maker
    get new_project_path
    old_token = css_select("meta[name=csrf-token]").first["content"]
    delete sign_out_path, headers: { "X-CSRF-Token" => old_token }
    sign_in_as maker

    post projects_path, params: { authenticity_token: old_token, project: { title: "Lantern", description: "Light" } },
                        headers: { "HTTP_REFERER" => new_project_url }
    assert_redirected_to new_project_url
    assert_equal "That page was out of date, so nothing was saved. Try again.", flash[:alert]
    assert_equal 0, maker.projects.count
  end
end
