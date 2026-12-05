# frozen_string_literal: true

require "test_helper"

class DirectUploadsTest < ActionDispatch::IntegrationTest
  test "a signed-in member can't get a direct upload URL" do
    sign_in_as(create_user)

    assert_no_difference -> { ActiveStorage::Blob.count } do
      post "/rails/active_storage/direct_uploads", as: :json, params: {
        blob: { filename: "x.html", byte_size: 4, checksum: Digest::MD5.base64digest("test"),
                content_type: "text/html" }
      }
    end

    assert_response :not_found
  end
end
