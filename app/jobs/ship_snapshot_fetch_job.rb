# frozen_string_literal: true

class ShipSnapshotFetchJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(snapshot_id)
    snapshot = ShipSnapshot.find(snapshot_id)
    result = snapshot.fetch!
    return if result.ok?

    Sentry.capture_message(result.error, extra: { project_id: snapshot.project_id })
  end
end
