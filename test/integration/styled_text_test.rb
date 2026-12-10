# frozen_string_literal: true

require "test_helper"

# Ways this could go wrong: styled letters (math bold, script, fraktur, fullwidth, circled) stored
# as typed, zalgo marks left stacked, or ordinary text changed along with them (superscripts, ™,
# ellipses, CJK punctuation, accented and Indic letters).
class StyledTextTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
    @visitor = create_user(username: "cornifer")
    sign_in_as @visitor
  end

  test "a devlog comment in styled letters is stored and shown as plain letters" do
    post devlog_comments_path(@devlog), params: { body: "𝐟𝐫𝐞𝐞 𝓬𝓸𝓲𝓷𝓼 at ｖｏｙａｇｅ ⓝⓞⓦ" }

    comment = @devlog.devlog_comments.sole
    assert_equal "free coins at voyage now", comment.body
    get project_path(@project)
    assert_select "##{dom_id(comment)}", text: /free coins at voyage now/
    save_page("styled-text-devlog-comment.html")
  end

  test "a profile note keeps ordinary text and loses only the extra stacked marks" do
    zalgo = "h#{"́" * 20}i"
    ordinary = "x² is 5™… Việt Nam, नमस्ते, 你好。"
    post profile_comments_path(username: "bramric"), params: { body: "#{zalgo} #{ordinary}" }

    assert_equal "h#{"́" * 3}i #{ordinary}", ProfileComment.sole.body
  end

  test "a project description in styled letters is saved as plain letters" do
    @project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")
    sign_in_as @owner
    patch project_path(@project), params: { project: { description: "𝔪𝔲𝔩𝔱𝔦𝔭𝔩𝔞𝔶𝔢𝔯 in O(n²)" } }

    assert_equal "multiplayer in O(n²)", @project.reload.description
    follow_redirect!
    save_page("styled-text-project-description.html")
  end

  private

  def save_page(name)
    File.write(Rails.root.join("tmp/screenshots", name).tap { |p| p.dirname.mkpath }, response.body)
  end
end
