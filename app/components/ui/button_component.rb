# frozen_string_literal: true

module Ui
  class ButtonComponent < BaseComponent
    VARIANTS = %i[primary secondary gold sky leaf grape danger ghost wait].freeze
    SIZES = %i[sm md lg icon].freeze

    def initialize(variant = :primary, label: nil, icon: nil, size: :md, href: nil, method: nil,
                   type: :button, disabled: false, full_width: false, form_id: nil, burst: nil,
                   tone: nil, **options)
      @label = label
      @icon = icon
      @form_id = form_id
      @tone = tone
      @variant = VARIANTS.include?(variant) ? variant : :primary
      @size = SIZES.include?(size) ? size : :md
      @href = href
      @method = method
      @type = type
      @disabled = disabled
      @full_width = full_width
      @burst = burst
      @options = options
    end

    def call
      if @href && @method.present?
        options = attrs
        form_options = { class: @full_width ? "w-full" : "contents" }.merge(options.delete(:form) || {})
        button_to(@href, method: @method, form: form_options, disabled: @disabled, **options) { body }
      elsif @href && @disabled
        tag.a(body, aria: { disabled: true }, **attrs)
      elsif @href
        link_to(@href, **attrs) { body }
      else
        tag.button(body, type: @type, disabled: @disabled, form: @form_id, **attrs)
      end
    end

    private

    def body
      text = content.presence || @label
      return text unless @icon

      safe_join([ render(IconComponent.new(@icon, class: "key__icon")), text ].compact)
    end

    def attrs
      options = press_data(merge_attrs(classes, @options))
      options[:data][:press_burst_value] = @burst if @burst
      options[:data][:press_tone_value] = @tone if @tone
      options
    end

    def classes
      [ "key", "key--#{@variant}", "key--#{@size}", (@size == :icon || @size == :sm ? "tap-target" : nil),
        (@full_width ? "key--block" : nil) ]
    end
  end
end
