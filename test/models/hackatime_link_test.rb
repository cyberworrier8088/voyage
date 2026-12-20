# frozen_string_literal: true

require "test_helper"

class HackatimeLinkTest < ActiveSupport::TestCase
  test "one Hackatime project cannot back two of the same person's projects" do
    user = create_user
    create_project(user: user, hackatime_names: %w[alpha], title: "First")
    second = create_project(user: user)

    link = second.hackatime_links.build(hackatime_project_name: "alpha")

    assert_not link.valid?
    assert_includes link.errors[:hackatime_project_name].to_sentence, "already linked to First"
  end

  test "names that differ only by case are separate Hackatime projects" do
    user = create_user
    create_project(user: user, hackatime_names: %w[alpha], title: "First")
    second = create_project(user: user)

    assert second.hackatime_links.build(hackatime_project_name: "Alpha").valid?
  end

  test "a name used on a deleted project or by someone else is free" do
    user = create_user
    gone = create_project(user: user, hackatime_names: %w[alpha])
    gone.delete_by!(actor: user)
    create_project(hackatime_names: %w[alpha])

    assert create_project(user: user).hackatime_links.build(hackatime_project_name: "alpha").valid?
  end
end
