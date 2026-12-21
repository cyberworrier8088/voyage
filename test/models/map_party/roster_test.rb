# frozen_string_literal: true

require "test_helper"

class MapParty::RosterTest < ActiveSupport::TestCase
  test "cleanup keeps a cursor that moved after the roster was read" do
    original_backend = MapParty::Roster.backend
    backend = MapParty::Roster::MemoryBackend.new
    MapParty::Roster.instance_variable_set(:@backend, backend)
    stale = { x: 0.1, y: 0.1, seen: 1.minute.ago.to_f, owner: "tab" }.to_json
    backend.write("moving", stale)
    backend.write("idle", stale)
    backend.define_singleton_method(:read_all) do
      snapshot = super()
      MapParty::Roster.put("moving", { x: 0.8, y: 0.8 }, owner: "tab")
      snapshot
    end

    assert_empty MapParty::Roster.all
    backend.singleton_class.remove_method(:read_all)
    assert_equal [ 0.8 ], MapParty::Roster.all.map { |cursor| cursor["x"] }
    assert_equal [ "moving" ], backend.read_all.keys
  ensure
    MapParty::Roster.instance_variable_set(:@backend, original_backend)
  end
end
