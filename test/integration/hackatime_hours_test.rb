# frozen_string_literal: true

require "test_helper"

class HackatimeHoursTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @project = create_project(user: @user, hackatime_names: %w[alpha beta gamma delta epsilon zeta])
    @project.hackatime_links.each_with_index do |link, index|
      link.update!(counted_seconds: (index + 1) * 3600)
    end
    sign_in_as(@user)
  end

  test "the biggest are the ones on show" do
    get project_path(@project)

    assert_select ".hackatime-hours__more li", text: /alpha/,
                  message: "the one hour project is the first to fold"
  end
end
