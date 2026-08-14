# frozen_string_literal: true

# Scripts, read from files rather than written in Ruby.
#
# A scenario is one YAML file under `config/scenes`: its cast, its backdrops,
# its scenes and the lines in them. `Dialogue` turns that file into objects the
# stage can render, and nothing else knows where the words came from — which is
# the point. Rewriting a conversation, adding a character or writing a whole new
# scenario is editing a file, not touching a view.
#
#   script = Dialogue.scenario("onboarding")
#   script.character(:aldren).name       # => "Aldren, Lord of the Marchlands"
#   script.scene("character").lines      # => [Dialogue::Line, ...]
#
# See `config/scenes/onboarding.yml` for the shape of a file, and
# `Ui::SceneComponent#play` for the other end of it.
module Dialogue
  Error = Class.new(StandardError)
  # Names a file could have got wrong, raised loudly rather than rendered as a
  # blank line: a script with a typo in it is a broken script.
  MissingKey = Class.new(Error)

  # Where scenarios are looked for, in order. An array so a test — or a plugin,
  # or an admin-authored directory later — can add its own without moving the
  # ones that ship with the app.
  mattr_accessor :paths, default: [ Rails.root.join("config/scenes") ]

  def self.scenario(name)
    key = name.to_s
    return load_scenario(key) if Rails.env.local?

    cache[key] ||= load_scenario(key)
  end

  # Every scenario on disk, for anything that wants to list them rather than
  # name one.
  def self.scenarios
    paths.flat_map { |dir| Dir.glob(dir.join("*.yml")).map { |file| File.basename(file, ".yml") } }.uniq.sort
  end

  def self.cache = @cache ||= {}

  def self.load_scenario(key)
    file = paths.lazy.map { |dir| dir.join("#{key}.yml") }.find(&:exist?)
    raise MissingKey, "no scenario named #{key.inspect} in #{paths.join(", ")}" if file.nil?

    Scenario.new(key, YAML.safe_load_file(file, symbolize_names: true))
  end

  private_class_method :cache, :load_scenario

  # `{{ name }}`, filled in from the bindings the caller passed.
  #
  # The template is trusted and its markup is rendered as written — it is source
  # in the repository. What gets poured into it is not, so every binding is
  # escaped on the way in unless it is already marked safe.
  def self.render(template, bindings)
    template.to_s.gsub(/\{\{\s*(\w+)\s*\}\}/) do
      key = Regexp.last_match(1).to_sym
      unless bindings.key?(key)
        raise MissingKey, "#{template.inspect} wants #{key.inspect}, which nobody passed"
      end

      ERB::Util.html_escape(bindings[key])
    end.html_safe
  end

  # The shared "a file named something that is not there" complaint.
  def self.fetch(hash, key, what)
    hash&.[](key.to_sym) || raise(MissingKey, "no #{what} named #{key.inspect}")
  end
end
