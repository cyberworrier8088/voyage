# frozen_string_literal: true

module Ui
  # One labelled form control, with its hint and its error text.
  #
  #   render Ui::FieldComponent.new(form: f, name: :description, as: :text_area, rows: 6)
  #
  # Input styling lives here and only here, so every text box, date picker and
  # checkbox in the app changes together.
  class FieldComponent < BaseComponent
    # The same shadow as `surface-sunken`, hand-rolled because a field wants a
    # stronger edge than a list does.
    #
    # No `focus:outline-none`: it was killing the app's own brass ring on every
    # text box, and a border recolour alone is a thinner signal than every
    # other control here gives.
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

    # `required: true` marks the label and puts the attribute on the control.
    # The model still judges the answer; this is so nobody has to submit the
    # form to find out which boxes are not optional.
    # `html_form:` is the id of the <form> a control outside it belongs to, for
    # the rare field that has to be drawn somewhere other than inside its own
    # form. `form:` is already taken by the builder, hence the second name.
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

    # A form with nothing behind it has a builder object of `false` rather than
    # nil, so safe navigation alone does not cover it.
    def errors
      return [] unless form.object.respond_to?(:errors)

      Array(form.object.errors[name])
    end

    def errors? = errors.any?

    def checkbox? = as == :check_box

    # `select` takes its choices positionally and splits the rest into two
    # hashes, so they are passed as `choices:` and unpacked below.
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

    # The hint was drawn next to the box and pointed at by nothing, so the one
    # reader who cannot see that it is next to the box never got it. The error
    # comes first because when a field has both, what went wrong outranks what
    # was being asked for.
    def described_by
      ids = [ (error_id if errors?), (hint_id if hint.present?) ].compact
      ids.any? ? ids.join(" ") : nil
    end
  end
end
