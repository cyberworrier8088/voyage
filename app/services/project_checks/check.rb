# frozen_string_literal: true

module ProjectChecks
  # One method per registered key, returning a Result, or nil when the check doesn't apply to this project.
  class Check
    class_attribute :registry, instance_writer: false, default: {}

    def self.check(key, severity)
      self.registry = registry.merge(key.to_s => severity.to_s)
    end

    def initialize(ctx)
      @ctx = ctx
    end

    private

    attr_reader :ctx

    def project = ctx.project

    def paths = ctx.tree.paths

    def pass(key, message = nil, evidence: [], severity: nil)
      Result.pass(key, severity || registry.fetch(key.to_s), message, evidence: evidence)
    end

    def failure(key, message, evidence: [], severity: nil)
      Result.failure(key, severity || registry.fetch(key.to_s), message, evidence: evidence)
    end

    def extension(path) = File.extname(path).delete_prefix(".").downcase

    def with_extension(*exts) = paths.select { |path| exts.include?(extension(path)) }

    def host_of(url)
      URI.parse(url.to_s.strip).host.to_s.downcase.delete_prefix("www.")
    rescue URI::InvalidURIError
      ""
    end

    def host_matches?(host, list) = list.any? { |entry| host == entry || host.end_with?(".#{entry}") }
  end
end
