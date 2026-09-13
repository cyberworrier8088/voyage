# frozen_string_literal: true

module Ui
  class ErrorsComponent < BaseComponent
    def initialize(record, base_only: false, heading: false, **options)
      @record = record
      @base_only = base_only
      @heading = heading
      @options = options
    end

    def render? = messages.any?

    def call
      tag.div(**merge_attrs("plate plate--warning px-4 py-3", @options), role: "alert") do
        safe_join([ heading, list ].compact)
      end
    end

    private

    def messages
      @messages ||= @base_only ? @record.errors[:base] : @record.errors.full_messages
    end

    def heading
      return unless @heading

      tag.p("#{helpers.pluralize(messages.size, 'problem')} stopped this from saving:",
            class: "mb-2 text-sm font-bold text-red-700")
    end

    def list
      tag.ul(class: "list-disc space-y-1 pl-5 text-sm font-semibold text-red-700") do
        safe_join(messages.map { |message| tag.li(message) })
      end
    end
  end
end
