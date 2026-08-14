# frozen_string_literal: true

module Ui
  # The only button in the app. Renders as <button>, <a> or a Rails
  # button_to form depending on what it is given, so the caller picks
  # semantics and the component keeps the look identical across all three.
  #
  #   render Ui::ButtonComponent.new(:primary, href: new_project_path)
  #   render Ui::ButtonComponent.new(:danger, href: x, method: :delete)
  #   render Ui::ButtonComponent.new(:ghost, type: :submit)
  #   render Ui::ButtonComponent.new(:danger, type: :submit, form_id: "withdraw")
  class ButtonComponent < BaseComponent
    VARIANTS = {
      # Gilded and lit: the single most important action on a page.
      # Glows hang off `--key-glow` rather than off `shadow-*`, because
      # `.btn-key` owns box-shadow outright. It is what gives a key its
      # height, and a variant that overwrote the property would flatten it.
      primary: "bg-gradient-to-b from-brass-400 to-brass-600 text-night-950 border-brass-700 " \
               "hover:from-brass-400 hover:to-brass-500 " \
               "[--key-glow-hover:0_0_24px_-4px_var(--color-brass-500)]",
      # Primary, plus a permanent ember glow. For a lone hero call-to-action
      # with nothing else on screen to compete with. It would be noise
      # anywhere a second button exists.
      beacon: "bg-gradient-to-b from-brass-400 to-brass-600 text-night-950 border-brass-700 " \
              "hover:from-brass-400 hover:to-brass-500 " \
              "[--key-glow:0_0_50px_-10px_var(--color-ember-500)] " \
              "[--key-glow-hover:0_0_70px_-6px_var(--color-ember-500)]",
      # Engraved into the panel; for everything alongside a primary.
      secondary: "bg-night-700/70 text-parchment-100 border-night-400/60 " \
                 "hover:bg-night-600/80 hover:border-brass-600/60",
      # Arcane purple; used for the Hackatime handshake and other links out.
      arcane: "bg-gradient-to-b from-arcane-500 to-arcane-700 text-parchment-100 border-arcane-700 " \
              "hover:from-arcane-300 hover:to-arcane-500",
      danger: "bg-ember-700/25 text-ember-300 border-ember-500/50 " \
              "hover:bg-ember-500 hover:text-parchment-100 hover:border-ember-500",
      ghost: "bg-transparent text-parchment-300 border-transparent " \
             "hover:text-brass-400 hover:border-brass-600/40"
    }.freeze

    # `btn-key` carries the chamfer-free square edge, the hard offset shadow and
    # the press travel. A button here is a thing you push, not a rectangle that
    # changes colour. Public because things that are not buttons have had to
    # borrow the look before, and restating it is how two of them drift.
    BASE_CLASSES = "btn-key inline-flex items-center justify-center border-2 font-medium tracking-wide " \
                   "cursor-pointer select-none"

    # `key-reach` on the two that draw under 44px: it leaves the key the size it
    # is and hangs an invisible 44px target off it. See the rule in
    # application.css for why the drawn size is not simply raised instead.
    SIZES = {
      # Square, for glyph keys that carry no caption.
      icon: "key-reach h-10 w-10 p-0 text-lg",
      sm: "key-reach px-3 py-1.5 text-xs gap-1.5",
      md: "px-4 py-2 text-sm gap-2",
      lg: "px-6 py-3 text-base gap-2.5"
    }.freeze

    # `label:` rather than a block is the norm here. A brace-block returning a
    # bare string does not survive being captured inside another component's
    # slot, which silently produces a button with no text, so the label is an
    # argument, and block content is only a fallback for rich markup.
    # `form_id:` is the HTML `form` attribute: it submits a form the button is
    # not inside. Needed wherever a second action sits in the middle of another
    # form, because a nested <form> is not nesting at all — the parser closes
    # the outer one at the inner </form> and every control after that point
    # stops belonging to anything.
    #
    # Not to be confused with `form:`, which is options for the wrapper
    # `button_to` generates when `href:` and `method:` are given.
    def initialize(variant = :primary, label: nil, size: :md, href: nil, method: nil, type: :button,
                   disabled: false, full_width: false, form_id: nil, **options)
      @label = label
      options[:form] = form_id if form_id
      @variant = VARIANTS.key?(variant) ? variant : :primary
      @size = SIZES.key?(size) ? size : :md
      @href = href
      @method = method
      @type = type
      @disabled = disabled
      @full_width = full_width
      @options = options
    end

    def call
      if @href && @method.present?
        # A state change: must be a form, not a link. Caller-supplied `form:`
        # options (turbo_confirm, mostly) merge onto ours rather than
        # replacing them.
        options = merge_attrs(classes, @options)
        form_options = { class: @full_width ? "w-full" : "contents" }.merge(options.delete(:form) || {})
        button_to(@href, method: @method, form: form_options, **options) { body }
      elsif @href
        link_to(@href, **merge_attrs(classes, @options)) { body }
      else
        tag.button(body, type: @type, disabled: @disabled, **merge_attrs(classes, @options))
      end
    end

    private

    def body = content.presence || @label

    private

    def classes
      [
        BASE_CLASSES,
        "disabled:opacity-40 disabled:cursor-not-allowed",
        SIZES[@size],
        VARIANTS[@variant],
        ("w-full" if @full_width)
      ]
    end
  end
end
