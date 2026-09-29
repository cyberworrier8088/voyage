# frozen_string_literal: true

require "test_helper"

class HardwareReviewTest < ActionDispatch::IntegrationTest
  ALL_CHECKS = ReviewDecision::HARDWARE_CHECKS.keys.index_with { "1" }.freeze
  CONDITIONAL = ReviewDecision::HARDWARE_CHECKS.select { |_, check| check[:unless] }.keys.freeze

  setup do
    @project = create_shipped_project(project_type: :hardware, platforms: [])
    @reviewer = create_reviewer
    sign_in_as @reviewer
  end

  def approve(**extra)
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "approve", message: "Approved.",
                         justification: "Build looks complete.", technical_features: "Custom PCB.",
                         alternate_tracking: "Lapse timelapses of the build." }.merge(extra)
    }
  end

  test "the panel shows the checklist on a hardware submission and not on software" do
    get review_project_path(@project, review_kind: "approve")

    assert_response :success
    assert_select "fieldset[data-review-form-target='hardware']"
    assert_select "input[name='review_decision[hardware_checks][bill_of_materials]']"
    assert_select "input[name='review_decision[hardware_not_applicable][schematic_picture]']"
    assert_select "input[name='review_decision[hardware_not_applicable][bill_of_materials]']", count: 0
    assert_select "input[name='review_decision[hardware_components][]'][value='pcb']"
    assert_select "input[name='review_decision[hardware_components][]'][value='cad']"
    assert_select "#hardware_override", count: 0
    assert_select ".review-evidence", text: /Hardware/

    software = create_shipped_project
    get review_project_path(software, review_kind: "approve")

    assert_select "fieldset[data-review-form-target='hardware']", count: 0
  end

  test "an approval with the checklist untouched is refused, with the boxes intact" do
    approve

    assert_response :unprocessable_content
    assert_not @project.reload.approved?
    assert_select "p[data-review-form-target='hardwareError']:not([hidden])",
                  text: /5 checks left/
    assert_select "textarea[name='review_decision[justification]']", text: "Build looks complete."
    assert_select "textarea[name='review_decision[message]']", text: "Approved."
  end

  test "a partly ticked checklist is refused and keeps what was ticked" do
    approve(hardware_checks: { "readme_render" => "1", "bill_of_materials" => "1" },
            hardware_not_applicable: { "schematic_picture" => "1" })

    assert_response :unprocessable_content
    assert_select "p[data-review-form-target='hardwareError']", text: /2 checks left/
    assert_select "#hardware_check_readme_render[checked]"
    assert_select "#hardware_na_schematic_picture[checked]"
    assert_select "#hardware_check_render_picture[checked]", count: 0
  end

  test "every check confirmed approves and is recorded on the approval" do
    approve(hardware_checks: ALL_CHECKS)

    assert @project.reload.approved?
    details = @project.events.find_by(kind: :approved).details
    assert_equal ReviewDecision::HARDWARE_CHECKS.keys.index_with { "confirmed" }, details["hardware_checks"]
    assert_equal false, details["hardware_override"]
  end

  test "a conditional check can be marked as not applying instead" do
    required = ALL_CHECKS.except(*CONDITIONAL)
    not_applicable = CONDITIONAL.index_with { "1" }

    approve(hardware_checks: required, hardware_not_applicable: not_applicable)

    assert @project.reload.approved?
    recorded = @project.events.find_by(kind: :approved).details["hardware_checks"]
    assert_equal "confirmed", recorded["bill_of_materials"]
    assert_equal "not_applicable", recorded["schematic_picture"]
  end

  test "a component-gated check is only required once its component is picked" do
    required = ALL_CHECKS.except(*CONDITIONAL, "pcb_files", "cad_files")
    not_applicable = CONDITIONAL.index_with { "1" }

    approve(hardware_checks: required, hardware_not_applicable: not_applicable)

    assert @project.reload.approved?
    recorded = @project.events.find_by(kind: :approved).details["hardware_checks"]
    assert_equal "not_applicable", recorded["pcb_files"]
    assert_equal "not_applicable", recorded["cad_files"]
  end

  test "picking a component requires that component's check" do
    required = ALL_CHECKS.except(*CONDITIONAL, "pcb_files", "cad_files")
    not_applicable = CONDITIONAL.index_with { "1" }

    approve(hardware_checks: required, hardware_not_applicable: not_applicable,
            hardware_components: [ "pcb" ])

    assert_response :unprocessable_content
    assert_not @project.reload.approved?

    approve(hardware_checks: required.merge("pcb_files" => "1"), hardware_not_applicable: not_applicable,
            hardware_components: [ "pcb" ])

    assert @project.reload.approved?
    recorded = @project.events.find_by(kind: :approved).details["hardware_checks"]
    assert_equal "confirmed", recorded["pcb_files"]
    assert_equal "not_applicable", recorded["cad_files"]
  end

  test "an unconditional check cannot be waved through as not applying" do
    approve(hardware_checks: ALL_CHECKS.except("bill_of_materials"),
            hardware_not_applicable: { "bill_of_materials" => "1" })

    assert_response :unprocessable_content
    assert_not @project.reload.approved?
  end

  test "a rejection needs no checklist" do
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "reject", message: "The BOM has no prices." }
    }

    assert @project.reload.rejected?
  end

  test "the override is not offered to a reviewer and is ignored if posted" do
    approve(hardware_override: "1")

    assert_response :unprocessable_content
    assert_not @project.reload.approved?
  end

  test "an admin can override the checklist, and the approval says so" do
    admin = create_user(admin: true)
    sign_in_as admin

    get review_project_path(@project, review_kind: "approve")
    assert_select "#hardware_override"

    approve(hardware_override: "1", hardware_checks: { "readme_render" => "1" })

    assert @project.reload.approved?
    details = @project.events.find_by(kind: :approved).details
    assert_equal true, details["hardware_override"]
    assert_equal "confirmed", details["hardware_checks"]["readme_render"]
    assert_equal "unconfirmed", details["hardware_checks"]["bill_of_materials"]
  end

  test "a software approval records no checklist" do
    software = create_shipped_project
    post review_project_decision_path(software), params: {
      review_decision: { verdict: "approve", message: "Approved.", justification: "Fine.",
                         technical_features: "A CLI.", alternate_tracking: "Read the commits by hand." }
    }

    assert software.reload.approved?
    assert_nil software.events.find_by(kind: :approved).details&.dig("hardware_checks")
  end
end
