# frozen_string_literal: true

module ShopCatalogueImport
  DEFAULT_PATH = Rails.root.join("local/YSWS-prize-catalogue-regional-pricing-2026-12-08.xlsx")

  REGIONS = {
    "USA" => :usa,
    "Canada" => :canada,
    "India" => :south_asia,
    "South Asia" => :south_asia,
    "Asia (gen.)" => :asia,
    "Europe (EU)" => :europe,
    "UK" => :uk,
    "Oceania" => :oceania,
    "Africa" => :africa,
    "South America" => :south_america
  }.freeze

  # "11 hrs ($64.20) [1][2]": dollars not stored, hours converted via ShopItem.coins_for_hours
  PRICED = /\A(\d+)\s*hrs?\b/i

  # Maps catalogue ID to shop kind (ID stable across renames)
  KINDS = {
    1 => :fun, 2 => :hardware, 3 => :hardware, 4 => :fun, 5 => :grant,
    6 => :fun, 7 => :hardware, 8 => :fun, 9 => :hardware, 10 => :fun,
    11 => :hardware, 12 => :tools, 13 => :grant, 14 => :hardware,
    15 => :tools, 16 => :hardware, 17 => :tools, 18 => :computers,
    20 => :tools, 21 => :hardware, 22 => :hardware, 23 => :hardware,
    24 => :computers, 25 => :fun, 26 => :fun, 27 => :computers,
    28 => :computers, 29 => :hardware, 30 => :tools, 31 => :tools,
    32 => :tools, 33 => :fun, 34 => :fun, 35 => :hardware, 36 => :tools,
    37 => :computers, 38 => :fun, 39 => :fun, 40 => :computers,
    41 => :computers, 42 => :fun, 43 => :computers, 44 => :computers,
    45 => :tools, 46 => :computers, 47 => :fun, 48 => :grant,
    49 => :grant, 50 => :computers
  }.freeze

  FALLBACK_KIND = :hardware

  Result = Struct.new(:created, :updated, :regions, :sources, :unavailable, keyword_init: true)

  class << self
    def run!(path: DEFAULT_PATH, io: $stdout)
      sheets = Xlsx.new(path)
      descriptions = descriptions_from(sheets)
      sources = sources_from(sheets)
      result = Result.new(created: 0, updated: 0, regions: 0, sources: 0, unavailable: 0)

      each_board_row(sheets) do |row|
        import_row(row, descriptions: descriptions, sources: sources, result: result)
      end

      report(result, io)
      result
    end

    private

    def each_board_row(sheets)
      rows = sheets.rows("Shop board")
      header = rows.find { |cells| cells["A"] == "ID" } or raise "No header row on the Shop board"
      columns = REGIONS.to_h { |label, region| [ header.key(label), region ] }
      columns.delete(nil)

      rows.each do |cells|
        id = Integer(cells["A"], exception: false)
        next if id.nil? || cells["C"].blank?

        yield({ id: id, tier: cells["B"], name: cells["C"].strip,
                prices: columns.to_h { |column, region| [ region, cells[column].to_s ] } })
      end
    end

    def import_row(row, descriptions:, sources:, result:)
      item = ShopItem.live.find_or_initialize_by(name: row[:name])
      new_record = item.new_record?

      item.assign_attributes(
        tier: row[:tier].to_s.downcase.presence || "micro",
        kind: KINDS.fetch(row[:id], FALLBACK_KIND),
        description: descriptions[row[:id]].presence || item.description
      )
      item.save!

      result.regions += replace_regions(item, row[:prices], result)
      result.sources += replace_sources(item, sources[row[:id]] || [])
      new_record ? result.created += 1 : result.updated += 1
    end

    def replace_regions(item, prices, result)
      item.shop_item_regions.destroy_all

      prices.count do |region, cell|
        text = cell.to_s.strip
        next false if text.blank?

        hours = text[PRICED, 1]
        result.unavailable += 1 if hours.nil?

        item.shop_item_regions.create!(
          region: region,
          hours: hours.to_i,
          unavailable_reason: (verdict(text) if hours.nil?)
        )
        true
      end
    end

    def verdict(text) = text.sub(/(\s*\[\d+\])+\s*\z/, "").strip.presence || "Not available in this region"

    def sources_from(sheets)
      rows = sheets.rows("Source index")
      by_id = Hash.new { |hash, key| hash[key] = [] }

      rows.each do |cells|
        id = Integer(cells["A"], exception: false)
        region = REGIONS[cells["C"].to_s.strip]
        next if id.nil? || region.nil? || cells["F"].blank?

        by_id[id] << { region: region, vendor: cells["E"].to_s.strip, url: cells["F"].to_s.strip }
      end

      by_id
    end

    def replace_sources(item, rows)
      item.shop_item_sources.destroy_all

      rows.count do |attrs|
        source = item.shop_item_sources.new(attrs)
        source.save
      end
    end

    def descriptions_from(sheets)
      sheets.rows("Catalogue").each_with_object({}) do |cells, out|
        id = Integer(cells["A"], exception: false)
        out[id] = cells["D"].to_s.strip if id
      end
    end

    def report(result, io)
      io.puts "Catalogue imported: #{result.created} new, #{result.updated} updated."
      io.puts "#{result.regions} region prices (#{result.unavailable} unavailable), #{result.sources} sources."
    end
  end

  class Xlsx
    NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"

    def initialize(path)
      require "zip"
      require "rexml/document"

      raise "No spreadsheet at #{path}" unless File.exist?(path)

      @zip = Zip::File.open(path.to_s)
      @strings = read_strings
      @sheets = read_sheet_index
    end

    def rows(sheet_name)
      target = @sheets.fetch(sheet_name) { raise "No sheet named #{sheet_name.inspect}" }
      doc = REXML::Document.new(@zip.read(target))

      REXML::XPath.match(doc, "//xmlns:row", "xmlns" => NS).map do |row|
        REXML::XPath.match(row, "xmlns:c", "xmlns" => NS).each_with_object({}) do |cell, out|
          value = cell_value(cell)
          out[cell.attributes["r"].to_s[/\A[A-Z]+/]] = value if value.present?
        end
      end
    end

    private

    def cell_value(cell)
      case cell.attributes["t"]
      when "s" then @strings[REXML::XPath.first(cell, "xmlns:v", "xmlns" => NS)&.text.to_i]
      when "inlineStr" then REXML::XPath.match(cell, ".//xmlns:t", "xmlns" => NS).map(&:text).join
      else REXML::XPath.first(cell, "xmlns:v", "xmlns" => NS)&.text
      end
    end

    # A shared string is a run of <t> pieces when part of it is styled, so the pieces are joined rather than the first one taken.
    def read_strings
      entry = @zip.find_entry("xl/sharedStrings.xml")
      return [] if entry.nil?

      REXML::XPath.match(REXML::Document.new(@zip.read(entry)), "//xmlns:si", "xmlns" => NS).map do |si|
        REXML::XPath.match(si, ".//xmlns:t", "xmlns" => NS).map(&:text).join
      end
    end

    # Sheet order in the workbook is not the order of the files, so neither can be assumed; the rels file maps relationship id to file.
    def read_sheet_index
      rels = REXML::XPath.match(REXML::Document.new(@zip.read("xl/_rels/workbook.xml.rels")), "//*[@Id]")
                         .to_h { |node| [ node.attributes["Id"], node.attributes["Target"] ] }

      REXML::XPath.match(REXML::Document.new(@zip.read("xl/workbook.xml")), "//xmlns:sheet", "xmlns" => NS)
                  .to_h do |sheet|
        target = rels[sheet.attributes.get_attribute_ns(
          "http://schemas.openxmlformats.org/officeDocument/2006/relationships", "id"
        )&.value]
        [ sheet.attributes["name"], "xl/#{target.to_s.delete_prefix('/xl/')}" ]
      end
    end
  end
end
