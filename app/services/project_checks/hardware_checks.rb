# frozen_string_literal: true

module ProjectChecks
  class HardwareChecks < Check
    check :hardware_bom, :soft
    check :hardware_pcb, :soft
    check :hardware_cad, :soft
    check :hardware_firmware, :soft

    BOM_NAME = /(\A|[^a-z])(bom|bill[\s_-]*of[\s_-]*materials)([^a-z]|\z)/i
    BOM_EXTENSIONS = %w[csv tsv xlsx xls ods md html txt pdf json].freeze
    KICAD = %w[kicad_pro kicad_sch kicad_pcb].freeze
    OTHER_PCB = %w[brd sch gbr gtl gbl gto gbo gts gbs drl epro eprj].freeze
    WIRING_IMAGE = /(wiring|schematic|circuit|diagram)/i
    IMAGE_EXTENSIONS = %w[png jpg jpeg svg webp gif pdf].freeze
    MESH = %w[stl obj 3mf].freeze
    EDITABLE_CAD = %w[step stp f3d f3z scad fcstd iges igs sldprt ipt blend skp].freeze
    FIRMWARE = %w[ino c cpp cc h hpp py rs go ts js mjs zig lua v sv vhd vhdl s asm].freeze

    def hardware_bom
      return unless project.hardware?

      files = paths.select { |p| File.basename(p).match?(BOM_NAME) && BOM_EXTENSIONS.include?(extension(p)) }
      return pass(:hardware_bom, evidence: files) if files.any?
      return pass(:hardware_bom, "Found in the README.") if ctx.readme.to_s.match?(/bill of materials|\bBOM\b/i)

      failure(:hardware_bom, "No bill of materials found. Add a BOM file (or a README section) listing every " \
                             "part by its exact name, with a link and a cost.")
    end

    def hardware_pcb
      return unless project.hardware?

      kicad = with_extension(*KICAD)
      if kicad.any?
        missing = KICAD.reject { |ext| kicad.any? { |p| extension(p) == ext } }
        return pass(:hardware_pcb, evidence: kicad.first(5)) if missing.empty?

        return failure(:hardware_pcb, "Some KiCad files are missing. Include the .kicad_pro, .kicad_sch and " \
                                      ".kicad_pcb files.", evidence: missing.map { |ext| ".#{ext}" })
      end

      other = with_extension(*OTHER_PCB) + paths.select { |p| p.downcase.include?("gerber") }
      return pass(:hardware_pcb, evidence: other.first(5)) if other.any?

      wiring = paths.select { |p| File.basename(p).match?(WIRING_IMAGE) && IMAGE_EXTENSIONS.include?(extension(p)) }
      return pass(:hardware_pcb, "Wiring diagram found.", evidence: wiring.first(5)) if wiring.any?

      failure(:hardware_pcb, "No schematic, PCB or wiring diagram found. If there's a PCB, include its source " \
                             "files (for KiCad: .kicad_pro, .kicad_sch and .kicad_pcb). If not, add a wiring diagram.")
    end

    def hardware_cad
      return unless project.hardware?

      meshes = with_extension(*MESH)
      return if meshes.empty?

      editable = with_extension(*EDITABLE_CAD)
      return pass(:hardware_cad, evidence: editable.first(5)) if editable.any?

      failure(:hardware_cad, "There are 3D models but only as meshes (#{meshes.map { |p| extension(p) }.uniq.join(', ')}). " \
                             "Include an editable format too, such as .step or .f3d.", evidence: meshes.first(5))
    end

    def hardware_firmware
      return unless project.hardware?

      files = with_extension(*FIRMWARE)
      return pass(:hardware_firmware, evidence: files.first(5)) if files.any?

      failure(:hardware_firmware, "No firmware source found. If the project needs firmware to work, include it.")
    end
  end
end
