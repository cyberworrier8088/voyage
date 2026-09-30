# frozen_string_literal: true

module ProjectChecks
  # Reads up to Context::MAX_FILES small source files as text. Nothing read here is run.
  class StructureChecks < Check
    check :project_files, :soft
    check :relative_paths, :soft
    check :absolute_paths, :soft

    GODOT = %w[gd tscn tres gdshader godot].freeze
    WEB = %w[html htm css].freeze
    SOURCE = (GODOT + WEB + %w[cs py js mjs cjs ts jsx tsx vue svelte java kt cpp cc c h hpp rs go rb lua ino swift
                               dart php sh]).freeze
    VENDORED = %r{(\A|/)(node_modules|vendor|addons|third_party|\.?venv|dist|build|\.godot|Library)/}
    UNITY_VERSION = "ProjectSettings/ProjectVersion.txt"
    MAX_EVIDENCE = 10

    RES_PATH = %r{res://([^"'\s)\]]*)}
    WEB_REF = /(?:\b(?:src|href)\s*=\s*["']|url\(\s*["']?)([^"')\s]+)/i
    # Absolute URLs, protocol- and root-relative paths, anchors, and anything built from template variables.
    SKIPPED_WEB_REF = %r{\A(?:[a-z][a-z0-9+.-]*:|/|#)|[{}$<>%]}i
    ABSOLUTE_PATH = %r{
      \b[A-Za-z]:[\\/]{1,2}(?:Users|Documents\sand\sSettings)[\\/]{1,2}[^\\/"'\s]+ |
      (?<![\w.~])/Users/[^/"'\s]+/ |
      (?<![\w.~])/home/[^/"'\s]+/(?:Desktop|Documents|Downloads|Projects|projects|dev|code|repos|src|git|workspace|\.[a-z]) |
      file:///[^\s"'<>)]+
    }x

    def project_files
      return if ctx.tree.truncated || !(godot? || unity?)

      missing = []
      missing << "project.godot" if godot? && godot_root.nil?
      missing << UNITY_VERSION if unity? && paths.none? { |p| p.end_with?(UNITY_VERSION) }
      engines = [ ("Godot" if godot?), ("Unity" if unity?) ].compact.to_sentence
      return pass(:project_files, "The #{engines} project files are there.") if missing.empty?

      failure(:project_files, "This looks like a #{engines} project, but #{missing.to_sentence} " \
                              "#{missing.one? ? "isn't" : "aren't"} in the repository, so it won't open for " \
                              "anyone who clones it.", evidence: missing)
    end

    def relative_paths
      return if ctx.tree.truncated

      godot_files = godot_root ? sources.select { |p| GODOT.include?(extension(p)) || File.basename(p) == "project.godot" } : []
      web_files = sources.select { |p| WEB.include?(extension(p)) }
      return if godot_files.empty? && web_files.empty?

      broken = ctx.files(godot_files + web_files).flat_map do |path, text|
        refs = WEB.include?(extension(path)) ? web_refs(path, text) : godot_refs(text)
        refs.reject { |_, resolved| exists?(resolved) }.map { |ref, resolved| "#{path}: #{ref}#{case_note(resolved)}" }
      end.uniq
      return pass(:relative_paths, "Every file the project refers to is in the repository.") if broken.empty?

      failure(:relative_paths, "#{broken.size} #{'reference'.pluralize(broken.size)} point to files that aren't " \
                               "in the repository, so the project will break for anyone who clones it. Commit " \
                               "the files, or fix the paths (they're case-sensitive).",
              evidence: broken.first(MAX_EVIDENCE))
    end

    def absolute_paths
      return if sources.empty?

      found = ctx.files(sources).flat_map do |path, text|
        text.each_line.with_index(1).filter_map do |line, number|
          match = line[ABSOLUTE_PATH]
          "#{path}:#{number}: #{match.truncate(80)}" if match
        end
      end
      return pass(:absolute_paths, "No paths to your own computer in #{ctx.files(sources).size} files read.") if found.empty?

      failure(:absolute_paths, "The code refers to files by a path on your own computer, which won't exist on " \
                               "anyone else's. Use paths relative to the project.",
              evidence: found.first(MAX_EVIDENCE))
    end

    private

    def godot? = paths.any? { |p| GODOT.include?(extension(p)) }

    def unity? = paths.any? { |p| %w[unity prefab].include?(extension(p)) }

    def godot_root
      return @godot_root if defined?(@godot_root)

      found = paths.select { |p| File.basename(p) == "project.godot" }.min_by { |p| p.count("/") }
      @godot_root = found && File.dirname(found)
    end

    def sources
      @sources ||= paths.select { |p| SOURCE.include?(extension(p)) }.grep_v(VENDORED)
                        .sort_by { |p| [ GODOT.include?(extension(p)) || WEB.include?(extension(p)) ? 0 : 1, p.count("/"), p ] }
    end

    def godot_refs(text)
      text.scan(RES_PATH).flatten.map { |ref| ref.split("::").first.to_s }
          .reject { |ref| ref.blank? || ref.start_with?(".godot/", ".import/") || ref.match?(/[%{}$+]/) }
          .uniq.map { |ref| [ "res://#{ref}", normalize(File.join(godot_root, ref)) ] }
    end

    def web_refs(path, text)
      text.scan(WEB_REF).flatten.reject { |ref| ref.match?(SKIPPED_WEB_REF) }.uniq.filter_map do |ref|
        clean = CGI.unescape(ref.split(/[?#]/).first.to_s)
        [ ref, normalize(File.join(File.dirname(path), clean)) ] if clean.present?
      end
    end

    def normalize(path) = Pathname.new(path).cleanpath.to_s.delete_suffix("/")

    def exists?(path) = file_set.include?(path) || dir_set.include?(path)

    def case_note(path)
      " (the file is there with different capitalisation)" if file_set.any? { |p| p.casecmp?(path) }
    end

    def file_set = @file_set ||= paths.to_set

    def dir_set
      @dir_set ||= paths.flat_map { |p| Pathname.new(p).descend.map(&:to_s)[0...-1] }.to_set
    end
  end
end
