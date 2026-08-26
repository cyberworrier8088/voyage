# frozen_string_literal: true

namespace :shop do
  desc "Import the prize catalogue from the pricing spreadsheet (default: the one in the repo root)"
  task :import, [ :path ] => :environment do |_task, args|
    path = args[:path].presence || ShopCatalogueImport::DEFAULT_PATH

    ShopCatalogueImport.run!(path: Pathname(path.to_s))
  end
end
