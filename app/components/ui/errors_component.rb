# frozen_string_literal: true

module Ui
  # Why a form did not save, in one box, spelled the same way everywhere.
  #
  # There were five hand-rolled copies of this list: two in the submission
  # forms, one in the way in, and two in the review screens, with three
  # different boxes around them. An error box that looks different depending on
  # which screen you are on reads as a different kind of problem.
  #
  #   render Ui::ErrorsComponent.new(project, heading: true)
  #   render Ui::ErrorsComponent.new(decision, base_only: true)
  class ErrorsComponent < BaseComponent
    # `base_only` for forms whose fields draw their own messages underneath
    # themselves (Ui::FieldComponent does), where repeating them up here says
    # everything twice.
    def initialize(record, base_only: false, heading: false, **options)
      @record = record
      @base_only = base_only
      @heading = heading
      @options = options
    end

    def render? = messages.any?

    def call
      tag.div(**merge_attrs("plate plate-warning px-4 py-3", @options)) do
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
