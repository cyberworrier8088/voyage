# frozen_string_literal: true

module Ui
  # A labelled form control with hint and error text.
  #
  #   render Ui::FieldComponent.new(form: f, name: :description, as: :text_area, rows: 6)
  #
  # All input styling lives here so every control in the app changes together.
  class FieldComponent < BaseComponent
    # No focus:outline-none — it was suppressing the app's brass focus ring.
    INPUT_CLASSES = <<~CLASSES.squish
      block w-full border-2 border-night-400/60 bg-night-950/70 px-3 py-2
      text-sm text-parchment-100 placeholder:text-parchment-500
      shadow-[inset_2px_2px_0_0_rgb(0_0_0/0.5)]
      transition-colors focus:border-brass-500
    CLASSES

    CHECKBOX_CLASSES = <<~CLASSES.squish
      h-4 w-4 rounded-none border-2 border-night-400 bg-night-950 text-brass-500
      accent-brass-500 focus:ring-2 focus:ring-brass-500/40 focus:ring-offset-0 cursor-pointer
    CLASSES

    ERROR_CLASSES = "border-ember-500 focus:border-ember-500 focus:ring-ember-500/30"

    # `required:` is UI only (marks label + control); the model still
    # validates. `html_form:` is the id of an external <form> this control
    # belongs to — named that and not `form:` since `form:` is the builder.
    def initialize(form:, name:, as: :text_field, label: nil, hint: nil, required: false,
                   html_form: nil, **input_options)
      @form = form
      @html_form = html_form
      @name = name
      @as = as
      @label = label
      @hint = hint
      @required = required
      @input_options = input_options
    end

    private

    attr_reader :form, :name, :as, :hint

    def required? = @required

    def label_text = @label || name.to_s.humanize

    # form.object can be `false` (not nil) when there's no backing object.
    def errors
      return [] unless form.object.respond_to?(:errors)

      Array(form.object.errors[name])
    end

    def errors? = errors.any?

    def checkbox? = as == :check_box

    def select? = as == :select

    def input
      options = @input_options.dup
      options[:form] = @html_form if @html_form.present?
      choices = options.delete(:choices)
      options[:required] = true if required?
      klass = checkbox? ? CHECKBOX_CLASSES : class_names(INPUT_CLASSES, (ERROR_CLASSES if errors?))
      options[:class] = class_names(klass, options[:class])
      options[:aria] = { invalid: (true if errors?), describedby: described_by }
        .compact.merge(options[:aria] || {})

      if select?
        select_options = { include_blank: options.delete(:include_blank) }.compact
        return form.select(name, choices, select_options, **options)
      end

      form.public_send(as, name, **options)
    end

    def error_id = "#{form.object_name}_#{name}_error"

    def hint_id = "#{form.object_name}_#{name}_hint"

    # Error id comes first: when a field has both, what went wrong outranks
    # the hint for screen reader announcement order.
    def described_by
      ids = [ (error_id if errors?), (hint_id if hint.present?) ].compact
      ids.any? ? ids.join(" ") : nil
    end
  end
end
