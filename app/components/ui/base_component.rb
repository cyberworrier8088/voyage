# frozen_string_literal: true

module Ui
  # Shared plumbing for app/components/ui. Rule: components own all styling,
  # views own none — a new look is a new component variant, not a class
  # string in a view.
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
