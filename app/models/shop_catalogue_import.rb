# frozen_string_literal: true

# Imports shop catalogue from YSWSprizecatalogueregionalpricing.xlsx.
#   bin/rails shop:import
# Idempotent, keyed on prize name. Regions and sources are replaced each run.
# Sheets: "Shop board" (prices), "Catalogue" (descriptions), "Source index" (vendors).
# Sources are admin-only.
module ShopCatalogueImport
  DEFAULT_PATH = Rails.root.join("YSWSprizecatalogueregionalpricing.xlsx")

  # Header text on the Shop board, and on the Source index's "Region" column,
  # against the enum ShopItemRegion stores.
  REGIONS = {
    "USA" => :usa,
    "Canada" => :canada,
    "India" => :india,
    "Asia (gen.)" => :asia,
    "Europe (EU)" => :europe,
    "UK" => :uk,
    "Oceania" => :oceania,
    "Africa" => :africa,
    "South America" => :south_america
  }.freeze

  # "11 hrs ($64.20) [1][2]" — dollars not stored, hours converted via ShopItem.coins_for_hours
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

  PLACEHOLDER_DIR = Rails.root.join("public/shop/placeholders")

  Result = Struct.new(:created, :updated, :regions, :sources, :unavailable, keyword_init: true)

  class << self
    def run!(path: DEFAULT_PATH, io: $stdout)
      sheets = Xlsx.new(path)
      descriptions = descriptions_from(sheets)
      sources = sources_from(sheets)
      result = Result.new(created: 0, updated: 0, regions: 0, sources: 0, unavailable: 0)

      FileUtils.mkdir_p(PLACEHOLDER_DIR)

      each_board_row(sheets) do |row|
        import_row(row, descriptions: descriptions, sources: sources, result: result)
      end

      report(result, io)
      result
    end

    private

    # --- The Shop board ----------------------------------------------------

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
      item = ShopItem.find_or_initialize_by(name: row[:name])
      new_record = item.new_record?

      item.assign_attributes(
        tier: row[:tier].to_s.downcase.presence || "micro",
        kind: KINDS.fetch(row[:id], FALLBACK_KIND),
        description: descriptions[row[:id]].presence || item.description,
        image_url: placeholder_for(row[:name])
      )
      item.save!

      result.regions += replace_regions(item, row[:prices], result)
      result.sources += replace_sources(item, sources[row[:id]] || [])
      new_record ? result.created += 1 : result.updated += 1
    end

    # --- Prices ------------------------------------------------------------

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

    # --- Sources -----------------------------------------------------------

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

    # --- Descriptions ------------------------------------------------------

    def descriptions_from(sheets)
      sheets.rows("Catalogue").each_with_object({}) do |cells, out|
        id = Integer(cells["A"], exception: false)
        out[id] = cells["D"].to_s.strip if id
      end
    end

    # --- Pictures ----------------------------------------------------------

    def placeholder_for(name)
      slug = name.parameterize.presence || Digest::SHA256.hexdigest(name).first(12)
      PLACEHOLDER_DIR.join("#{slug}.svg").write(placeholder_svg(name))
      "/shop/placeholders/#{slug}.svg"
    end

    def placeholder_svg(name)
      lines = wrap(name)
      text = lines.each_with_index.map do |line, index|
        %(<tspan x="300" y="#{300 + (index * 34)}">#{ERB::Util.html_escape(line)}</tspan>)
      end.join

      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 400" role="img" aria-label="#{ERB::Util.html_escape(name)}">
          <!-- Generated by ShopCatalogueImport. Stands in until somebody
               photographs the prize; attach a real picture on the item's
               admin form and this stops being used. -->
          <rect width="600" height="400" fill="#1f232e"/>
          <rect x="12" y="12" width="576" height="376" fill="none" stroke="#bf9a80" stroke-opacity=".35" stroke-width="3"/>
          <circle cx="300" cy="180" r="62" fill="none" stroke="#866a55" stroke-opacity=".55" stroke-width="4"/>
          <path d="M270 196l22-28 18 21 14-15 26 32z" fill="#866a55" fill-opacity=".7"/>
          <text font-family="serif" font-size="26" fill="#bf9a80" fill-opacity=".8" text-anchor="middle">#{text}</text>
        </svg>
      SVG
    end

    def wrap(name, width: 30, lines: 2)
      words = name.split
      rows = words.each_with_object([ "" ]) do |word, out|
        if out.last.empty?
          out[-1] = word
        elsif out.last.length + word.length + 1 <= width
          out[-1] = "#{out.last} #{word}"
        else
          out << word
        end
      end

      rows.first(lines).tap { |kept| kept[-1] = "#{kept.last.first(width - 1)}…" if rows.length > lines }
    end

    def report(result, io)
      io.puts "Catalogue imported: #{result.created} new, #{result.updated} updated."
      io.puts "#{result.regions} region prices (#{result.unavailable} unavailable), #{result.sources} sources."
    end
  end

  # An .xlsx is a zip of XML. Only what this import needs is read: the sheet
  # names, the shared string table every text cell points into, and the cells
  # themselves as { "A" => "1", "B" => "Micro" } per row.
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

    # A shared string is a run of <t> pieces when part of it is styled, so the
    # pieces are joined rather than the first one taken.
    def read_strings
      entry = @zip.find_entry("xl/sharedStrings.xml")
      return [] if entry.nil?

      REXML::XPath.match(REXML::Document.new(@zip.read(entry)), "//xmlns:si", "xmlns" => NS).map do |si|
        REXML::XPath.match(si, ".//xmlns:t", "xmlns" => NS).map(&:text).join
      end
    end

    # The workbook lists sheets by name against a relationship id; the rels
    # file turns that id into the file the sheet is actually in. Sheet order in
    # the workbook is not the order of the files, so neither can be assumed.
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
