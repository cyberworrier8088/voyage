# frozen_string_literal: true

module Ui
  # One labelled form control, including its hint and its error text.
  #
  #   render Ui::FieldComponent.new(form: f, name: :title)
  #   render Ui::FieldComponent.new(form: f, name: :description, as: :text_area, rows: 6)
  #   render Ui::FieldComponent.new(form: f, name: :admin, as: :check_box)
  #
  # Input styling lives here and only here, so every text box, date picker and
  # checkbox in the app changes together.
  class FieldComponent < BaseComponent
    # Square, thick-edged and sunk into the page: a slot you drop something
    # into rather than a rounded web input. The same treatment as
    # `surface-sunken`, hand-rolled rather than composed because a field wants a
    # stronger edge than a list does, but the same shadow, so the two agree.
    #
    # No `focus:outline-none`: it was killing the app's own brass ring on every
    # text box in the app, and a border recolour on its own is a thinner signal
    # than every other control here gives. The ring and the brass border now
    # land together.
    INPUT_CLASSES = <<~CLASSES.squish
      block w-full border-2 border-night-400/60 bg-night-950/70 px-3 py-2
      text-sm text-parchment-100 placeholder:text-parchment-500/60
      shadow-[inset_2px_2px_0_0_rgb(0_0_0/0.5)]
      transition-colors focus:border-brass-500
    CLASSES

    CHECKBOX_CLASSES = <<~CLASSES.squish
      h-4 w-4 rounded-none border-2 border-night-400 bg-night-950 text-brass-500
      accent-brass-500 focus:ring-2 focus:ring-brass-500/40 focus:ring-offset-0 cursor-pointer
    CLASSES

    ERROR_CLASSES = "border-ember-500 focus:border-ember-500 focus:ring-ember-500/30"

    # `required: true` marks the label with an asterisk and puts the attribute
    # on the control. The model is still what judges an answer; this is so
    # nobody has to submit the form to find out which two boxes are not
    # optional.
    def initialize(form:, name:, as: :text_field, label: nil, hint: nil, required: false,
                   **input_options)
      @form = form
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

    # A form with nothing behind it (`form_with url:` and a bare scope) has no
    # errors to report, and its builder's object is `false` rather than nil, so
    # safe navigation alone does not cover it.
    def errors
      return [] unless form.object.respond_to?(:errors)

      Array(form.object.errors[name])
    end

    def errors? = errors.any?

    # Checkboxes need the label beside the box, not above it, and different
    # enough in layout to be worth branching in the template.
    def checkbox? = as == :check_box

    # `select` is the one helper whose signature does not fit the pattern: it
    # takes its choices positionally and splits the rest into two separate
    # hashes. Pass them as `choices:` and this sorts it out.
    def select? = as == :select

    def input
      options = @input_options.dup
      choices = options.delete(:choices)
      options[:required] = true if required?
      klass = checkbox? ? CHECKBOX_CLASSES : class_names(INPUT_CLASSES, (ERROR_CLASSES if errors?))
      options[:class] = class_names(klass, options[:class])
      options[:aria] = { invalid: true, describedby: error_id }.merge(options[:aria] || {}) if errors?

      if select?
        select_options = { include_blank: options.delete(:include_blank) }.compact
        return form.select(name, choices, select_options, **options)
      end

      form.public_send(as, name, **options)
    end

    def error_id = "#{form.object_name}_#{name}_error"
  end
end
