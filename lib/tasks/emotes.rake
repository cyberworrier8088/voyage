# frozen_string_literal: true

namespace :emotes do
  desc "Refresh the map reaction images in public/emotes from cachet"
  task fetch: :environment do
    MapParty.fetch!.each { |path| puts "wrote #{path}" }
  end
end
