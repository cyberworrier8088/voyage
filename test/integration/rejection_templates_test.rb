# frozen_string_literal: true

require "test_helper"

# Canned rejection reasons offered above the reviewer's comment box.
class RejectionTemplatesTest < ActionDispatch::IntegrationTest
  test "the reject pane offers a button for each template" do
    project = create_shipped_project
    sign_in_as create_reviewer

    get review_project_path(project, review_kind: "reject")

    assert_select "div[data-review-form-target='rejectionTemplates']" do
      ReviewDecision::REJECTION_TEMPLATES.each do |_, template|
        assert_select "button[data-template=?]", template[:text], text: template[:label]
      end
    end
  end

  test "the templates are not offered on the approve pane" do
    project = create_shipped_project
    sign_in_as create_reviewer

    get review_project_path(project, review_kind: "approve")

    assert_select "div[data-review-form-target='rejectionTemplates'][hidden]"
  end
end
