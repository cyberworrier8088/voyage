# frozen_string_literal: true

class ShipSnapshotFetchJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(snapshot_id)
    snapshot = ShipSnapshot.find(snapshot_id)
    result = snapshot.fetch!
    return if result.ok?

    ErrorReport.record(source: self.class.name, message: result.error, subject: snapshot.project)
  end
end
