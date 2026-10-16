# frozen_string_literal: true

module Ui
  class InputComponent < BaseComponent
    KINDS = %i[text_field text_area email_field url_field number_field date_field datetime_local_field
               password_field search_field telephone_field file_field select check_box radio_button].freeze
    TICKS = %i[check_box radio_button].freeze

    def initialize(name:, form: nil, as: :text_field, value: nil, choices: nil, selected: nil,
                   checked: nil, invalid: false, html_form: nil, **options)
      @form = form
      @html_form = html_form
      @name = name
      @as = KINDS.include?(as) ? as : :text_field
      @value = value
      @choices = choices
      @selected = selected
      @checked = checked
      @invalid = invalid
      @options = options
    end

    def call
      @form ? builder_control : tag_control
    end

    private

    def tick? = TICKS.include?(@as)

    def classes
      return "tick" if tick?

      [ "field", (@as == :file_field ? "field--file" : nil), (@invalid ? "field--invalid" : nil) ]
    end

    def options
      options = @options.dup
      options[:class] = class_names(classes, options[:class])
      options[:value] = @value unless @value.nil? || tick? || @as == :select
      options[:form] = @html_form if @html_form.present?
      if @as == :file_field
        data = (options[:data] || {}).dup
        data[:controller] = [ data[:controller], "dropzone" ].compact.join(" ")
        options[:data] = data
      end
      options
    end

    def builder_control
      case @as
      when :select
        select_options = { include_blank: @options[:include_blank], selected: @selected }.compact
        opts = options.except(:include_blank)
        @form.select(@name, @choices, select_options, **opts)
      when :check_box
        @form.check_box(@name, options.merge(checked_option))
      when :radio_button
        @form.radio_button(@name, @value, options.except(:value).merge(checked_option))
      else
        @form.public_send(@as, @name, **options)
      end
    end

    def checked_option = @checked.nil? ? {} : { checked: @checked }

    def tag_control
      case @as
      when :select
        opts = options
        blank = opts.delete(:include_blank)
        choices = @choices.respond_to?(:to_str) ? @choices : options_for_select(@choices, @selected)
        choices = safe_join([ tag.option(blank == true ? "" : blank, value: ""), choices ]) if blank
        select_tag(@name, choices, **opts)
      when :check_box
        check_box_tag(@name, @value.nil? ? "1" : @value, !!@checked, **options.except(:value))
      when :radio_button
        radio_button_tag(@name, @value, !!@checked, **options.except(:value))
      when :text_area
        text_area_tag(@name, @value, **options.except(:value))
      when :file_field
        file_field_tag(@name, **options.except(:value))
      else
        public_send(:"#{@as}_tag", @name, @value, **options.except(:value))
      end
    end
  end
end
