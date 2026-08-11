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
    # Square, thick-edged and sunk into the page — a slot you drop something
    # into rather than a rounded web input.
    INPUT_CLASSES = <<~CLASSES.squish
      block w-full border-2 border-night-400/60 bg-night-950/70 px-3 py-2
      text-sm text-parchment-100 placeholder:text-parchment-500/60
      shadow-[inset_2px_2px_0_0_rgb(0_0_0/0.6)]
      transition-colors focus:border-brass-500 focus:outline-none
    CLASSES

    CHECKBOX_CLASSES = <<~CLASSES.squish
      h-4 w-4 rounded-none border-2 border-night-400 bg-night-950 text-brass-500
      accent-brass-500 focus:ring-2 focus:ring-brass-500/40 focus:ring-offset-0 cursor-pointer
    CLASSES

    ERROR_CLASSES = "border-ember-500 focus:border-ember-500 focus:ring-ember-500/30"

    def initialize(form:, name:, as: :text_field, label: nil, hint: nil, **input_options)
      @form = form
      @name = name
      @as = as
      @label = label
      @hint = hint
      @input_options = input_options
    end

    private

    attr_reader :form, :name, :as, :hint

    def label_text = @label || name.to_s.humanize

    def errors = Array(form.object&.errors&.[](name))

    def errors? = errors.any?

    # Checkboxes need the label beside the box, not above it — different
    # enough in layout to be worth branching in the template.
    def checkbox? = as == :check_box

    def input
      options = @input_options.dup
      klass = checkbox? ? CHECKBOX_CLASSES : class_names(INPUT_CLASSES, (ERROR_CLASSES if errors?))
      options[:class] = class_names(klass, options[:class])
      options[:aria] = { invalid: true, describedby: error_id }.merge(options[:aria] || {}) if errors?

      form.public_send(as, name, **options)
    end

    def error_id = "#{form.object_name}_#{name}_error"
  end
end
