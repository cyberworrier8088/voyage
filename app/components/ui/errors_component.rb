# frozen_string_literal: true

module Ui
  # Why a form did not save, in one box, styled the same everywhere.
  #
  #   render Ui::ErrorsComponent.new(project, heading: true)
  #   render Ui::ErrorsComponent.new(devlog, base_only: true)
  class ErrorsComponent < BaseComponent
    # base_only: true for forms whose fields already render their own errors
    # (Ui::FieldComponent does), to avoid repeating messages.
    def initialize(record, base_only: false, heading: false, **options)
      @record = record
      @base_only = base_only
      @heading = heading
      @options = options
    end

    def render? = messages.any?

    def call
      tag.div(**merge_attrs("card card-warning px-4 py-3", @options)) do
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
            class: "mb-2 text-sm font-semibold text-ember-300")
    end

    def list
      tag.ul(class: "list-disc space-y-1 pl-5 text-sm text-ember-300") do
        safe_join(messages.map { |message| tag.li(message) })
      end
    end
  end
end
