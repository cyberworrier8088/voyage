# frozen_string_literal: true

module SettingsHelper
  # Keys match SETTINGS in app/javascript/settings.js; values live in localStorage, not the database.
  PLAYBACK_SWITCHES = {
    "typing" => [ "Dialogue typing", "Types dialogue lines one character at a time." ],
    "transitions" => [ "Page transitions", "Plays the loading screen transition between pages." ],
    "chest" => [ "Reward chest animation",
                 "Opens a chest when a review is returned." ],
    "sound" => [ "Sound", "Plays button sounds and other site audio." ],
    "cursors" => [ "Multiplayer cursors",
                   "Shows other people's cursors and reactions on the map and shares yours with them." ],
    "chat" => [ "Map chat", "Shows other people's chat bubbles on the map and lets you press T to type a message." ],
    "reduced" => [ "Reduced animation",
                   "Turns off all animation. Text appears at once. The chest and walking skip animation. " \
                   "The flat map replaces the 3D island. Characters and GIFs show a still frame. " \
                   "Clicking a large GIF plays it." ],
    "lowWater" => [ "Low water quality",
                    "Draws the water at half resolution and half frame rate (15 frames a second instead of 30) " \
                    "so the map runs faster on slow devices. It turns on by itself if the map runs slowly. " \
                    "If you turn it off, it stays off." ]
  }.freeze
  OFF_BY_DEFAULT = %w[sound reduced lowWater].freeze

  def playback_switch(key, data:)
    label, hint = PLAYBACK_SWITCHES.fetch(key)

    tag.li(class: "settings-row") do
      safe_join([
        tag.span(class: "settings-row__label") do
          safe_join([
            label_tag("setting-#{key}", label),
            render(Ui::HintComponent.new(label: "About #{label.downcase}", id: "hint-#{key}", inline: false)
                                    .with_content(hint))
          ])
        end,
        render(Ui::InputComponent.new(name: key, as: :check_box, checked: OFF_BY_DEFAULT.exclude?(key), id: "setting-#{key}",
                                      class: "switch", role: "switch", data: data))
      ])
    end
  end
end
