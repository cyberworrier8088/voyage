# frozen_string_literal: true

module SettingsHelper
  # Keys match SETTINGS in app/javascript/settings.js; values live in localStorage, not the database.
  PLAYBACK_SWITCHES = {
    "typing" => [ "Dialogue typing", "Types dialogue lines one character at a time." ],
    "transitions" => [ "Page transitions", "Plays the loading screen transition between pages." ],
    "chest" => [ "Reward chest animation",
                 "Opens a chest when a review is returned instead of showing the result at once." ],
    "sound" => [ "Sound", "Plays button sounds and other site audio." ],
    "cursors" => [ "Multiplayer cursors",
                   "Shows other people's cursors and reactions on the map and shares yours with them." ]
  }.freeze

  def playback_switch(key, data:)
    label, hint = PLAYBACK_SWITCHES.fetch(key)

    tag.li(class: "settings-row") do
      safe_join([
        tag.span(class: "settings-row__label") do
          safe_join([
            label_tag("setting-#{key}", label),
            tag.span(class: "hint") do
              tag.button(render(Ui::IconComponent.new(:info)), type: "button", class: "hint__button",
                         aria: { label: "About #{label.downcase}", describedby: "hint-#{key}" }) +
                tag.span(hint, role: "tooltip", id: "hint-#{key}", class: "hint__bubble")
            end
          ])
        end,
        render(Ui::InputComponent.new(name: key, as: :check_box, checked: true, id: "setting-#{key}",
                                      class: "switch", role: "switch", data: data))
      ])
    end
  end
end
