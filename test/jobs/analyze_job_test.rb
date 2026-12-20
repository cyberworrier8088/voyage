# frozen_string_literal: true

require "test_helper"

class AnalyzeJobTest < ActiveJob::TestCase
  # An image, because only analyzers that read the file download it.
  PNG = Base64.decode64(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
  )

  def create_blob
    ActiveStorage::Blob.create_and_upload!(io: StringIO.new(PNG), filename: "dot.png", content_type: "image/png")
  end

  def reports_from
    reported = []
    original = Sentry.method(:capture_exception)
    Sentry.define_singleton_method(:capture_exception) { |error, **| reported << error }
    yield
    reported
  ensure
    Sentry.define_singleton_method(:capture_exception, original)
  end

  test "a blob purged before analysis is dropped without a report" do
    blob = create_blob
    blob.purge

    reported = reports_from { ActiveStorage::AnalyzeJob.perform_now(blob) }

    assert_empty reported
  end

  test "a file missing for a blob that still exists is reported" do
    blob = create_blob
    blob.service.delete(blob.key)

    reported = reports_from { ActiveStorage::AnalyzeJob.perform_now(blob) }

    assert_equal [ ActiveStorage::FileNotFoundError ], reported.map(&:class)
  end
end
