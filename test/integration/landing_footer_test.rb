# frozen_string_literal: true

require "test_helper"

class LandingFooterTest < ActionDispatch::IntegrationTest
  test "a visitor reaches the college credit page from the landing footer" do
    get root_path

    assert_select ".landing-footer a[href=?]", college_path, text: "College Credit"
    path = Rails.root.join("tmp/screenshots/feature-gaps/landing-footer.html")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, css_select(".landing-footer").to_html)

    get college_path
    assert_response :success
  end
end
