# frozen_string_literal: true

module Dialogue
  Error = Class.new(StandardError)
  MissingKey = Class.new(Error)

  mattr_accessor :paths, default: [ Rails.root.join("config/scenes") ]

  def self.scenario(name)
    key = name.to_s
    return load_scenario(key) if Rails.env.local?

    cache[key] ||= load_scenario(key)
  end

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

  # Template is trusted repo source; bindings are not, so each one is HTML-escaped unless already safe.
  def self.render(template, bindings)
    template.to_s.gsub(/\{\{\s*(\w+)\s*\}\}/) do
      key = Regexp.last_match(1).to_sym
      unless bindings.key?(key)
        raise MissingKey, "#{template.inspect} wants #{key.inspect}, which nobody passed"
      end

      ERB::Util.html_escape(bindings[key])
    end.html_safe
  end

  def self.fetch(hash, key, what)
    hash&.[](key.to_sym) || raise(MissingKey, "no #{what} named #{key.inspect}")
  end
end
