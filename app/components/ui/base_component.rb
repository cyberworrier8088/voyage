# frozen_string_literal: true

module Ui
  class BaseComponent < ViewComponent::Base
    private

    def merge_attrs(base_classes, options = {})
      options = options.symbolize_keys
      extra = options.delete(:class)
      options.merge(class: class_names(base_classes, extra))
    end

    def class_names(*args) = helpers.token_list(*args)

    def press_data(options = {})
      data = (options[:data] || {}).dup
      data[:controller] = [ data[:controller], "press" ].compact.join(" ")
      options.merge(data: data)
    end
  end
end
