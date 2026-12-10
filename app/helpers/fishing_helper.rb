# frozen_string_literal: true

module FishingHelper
  def fish_weight(grams)
    grams < 1000 ? "#{grams} g" : "#{format('%.2f', grams / 1000.0)} kg"
  end

  def fish_icon(fish, size: :tile)
    if fish.sprite
      tag.span(class: [ "fish-sprite", "fish-sprite--#{size}" ], style: "--sprite: #{fish.sprite}", aria: { hidden: true })
    else
      tag.svg(class: [ "fish-shape", "fish-shape--#{size}" ], style: "--fish-color: #{fish.color}", aria: { hidden: true }) do
        tag.use(href: "#fishing-fish")
      end
    end
  end

  def gear_option(item, counts, selected)
    unlocked = item.unlocked?(counts)
    tag.option(unlocked ? item.name : "#{item.name} (#{item.unlock})", value: item.key, selected: item == selected,
               disabled: !unlocked, data: { name: item.name, effect: item.effect })
  end
end
