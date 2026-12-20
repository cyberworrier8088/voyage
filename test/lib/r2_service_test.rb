# frozen_string_literal: true

require "test_helper"
require "active_storage/service/r2_service"

class R2ServiceTest < ActiveSupport::TestCase
  test "a file deleted between the existence check and the read raises FileNotFoundError" do
    service = ActiveStorage::Service::R2Service.new(
      public_url: "https://files.example.test", bucket: "bucket", region: "auto", stub_responses: true
    )
    service.client.client.stub_responses(:head_object, { content_length: 5 })
    service.client.client.stub_responses(:get_object, "NoSuchKey")

    assert_raises(ActiveStorage::FileNotFoundError) { service.download("key") { |_chunk| } }
  end
end
