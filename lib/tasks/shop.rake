# frozen_string_literal: true

namespace :shop do
  desc "Import the prize catalogue from a pricing spreadsheet: shop:import[/path/to.xlsx] (default: the copy under local/)"
  task :import, [ :path ] => :environment do |_task, args|
    path = Pathname((args[:path].presence || ShopCatalogueImport::DEFAULT_PATH).to_s)
    abort "No spreadsheet at #{path}. Pass one: bin/rails \"shop:import[/path/to.xlsx]\"" unless path.file?

    ShopCatalogueImport.run!(path: path)
  end
end
