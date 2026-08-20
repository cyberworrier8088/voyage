# frozen_string_literal: true

require "test_helper"

# The list of linked Hackatime projects, for somebody who tracks everything
# they do. The hours are the answer and the list is the working out, so the
# working out is not allowed to take the page over.
class HackatimeHoursTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @project = create_project(user: @user, hackatime_names: %w[alpha beta gamma delta epsilon zeta])
    @project.hackatime_links.each_with_index do |link, index|
      link.update!(counted_seconds: (index + 1) * 3600)
    end
    sign_in_as(@user)
  end

  test "four stand open and the rest fold away" do
    get project_path(@project)

    assert_select ".hackatime-hours__open li", 4
    assert_select ".project-summary details summary", text: /Show 2 more/
  end

  test "the folded ones are still in the response" do
    get project_path(@project)

    assert_select ".hackatime-hours__more li", 2
    %w[alpha beta gamma delta epsilon zeta].each do |name|
      assert_select "body", text: /#{name}/, message: "#{name} is missing"
    end
  end

  test "the biggest are the ones on show" do
    get project_path(@project)

    assert_select ".hackatime-hours__more li", text: /alpha/,
                  message: "the one hour project is the first to fold"
  end

  test "a short list has nothing to fold" do
    project = create_project(user: @user, hackatime_names: %w[solo])

    get project_path(project)

    assert_select ".project-summary details", count: 0
  end
end
