# frozen_string_literal: true

module Ui
  # Shared plumbing for the design system.
  #
  # The rule for everything under app/components/ui: components own all
  # styling, views own none. A view should never contain a colour, a shadow or
  # a border radius. If a view needs a new look, that is a new component
  # variant, not a one-off class string.
  class BaseComponent < ViewComponent::Base
    private

    # Merges a caller-supplied :class onto the component's own classes and
    # passes the rest of the options through as HTML attributes, so any
    # component can take `class:`, `data:`, `aria-*` without special-casing.
    def merge_attrs(base_classes, options = {})
      options = options.symbolize_keys
      extra = options.delete(:class)
      options.merge(class: class_names(base_classes, extra))
    end

    def class_names(*args) = helpers.token_list(*args)
  end
end
