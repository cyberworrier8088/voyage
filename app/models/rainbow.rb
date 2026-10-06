# frozen_string_literal: true

# One row per rainbow that has been on the map, so its pot pays each person once.
# A rotation rainbow is keyed by its time slot; an admin's rainbow has no slot and is created when it is set.
class Rainbow < ApplicationRecord
  has_many :ledger_entries, as: :source, dependent: :restrict_with_error

  def self.current(at = Time.current)
    return unless MapWeather.current(at).key == "rainbow"
    return where(slot: nil).order(:id).last || create! if Setting.current.map_weather == "rainbow"

    find_or_create_by!(slot: MapWeather.slot(at))
  rescue ActiveRecord::RecordNotUnique
    retry
  end

  def self.found_this_week?(user)
    LedgerEntry.where(user: user, kind: :rainbow_pot, created_at: Time.current.all_week).exists?
  end

  def emptied_by?(user) = self.class.found_this_week?(user) || LedgerEntry.paid?(user: user, kind: :rainbow_pot, source: self)
end
