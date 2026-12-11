# frozen_string_literal: true

module Ui
  class FieldComponent < BaseComponent
    def initialize(form:, name:, as: :text_field, label: nil, hint: nil, note: nil, required: false,
                   required_note: true, html_form: nil, hide_label: false, **input_options)
      @hide_label = hide_label
      @form = form
      @html_form = html_form
      @name = name
      @as = as
      @label = label
      @hint = hint
      @note = note
      @required = required
      @required_note = required_note
      @input_options = input_options
    end

    private

    attr_reader :form, :name, :as, :hint, :note

    def required? = @required

    def required_note? = required? && @required_note

    def label_text = @label || name.to_s.humanize

    def errors
      return [] unless form.object.respond_to?(:errors)

      Array(form.object.errors[name])
    end

    def errors? = errors.any?

    def checkbox? = as == :check_box

    def input
      options = @input_options.dup
      options[:html_form] = @html_form if @html_form.present?
      options[:required] = true if required?
      options[:aria] = { invalid: (true if errors?), describedby: described_by }
        .compact.merge(options[:aria] || {})

      render InputComponent.new(form: form, name: name, as: as, invalid: errors?, **options)
    end

    def label_options(css) = { class: css, for: @input_options[:id] }.compact

    def id_prefix = [ form.options[:namespace], form.object_name.presence ].compact.join("_")

    def id_stem = @input_options[:id] || "#{id_prefix}_#{name}"

    def error_id = "#{id_stem}_error"

    def hint_id = "#{id_stem}_hint"

    def described_by
      ids = [ (error_id if errors?), (hint_id if hint.present?) ].compact
      ids.any? ? ids.join(" ") : nil
    end
  end
end
