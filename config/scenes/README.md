# Writing a cutscene

A cutscene is one YAML file in this directory. No Ruby required to add one.

## 1. Write the file

`config/scenes/tavern.yml`

```yaml
title: The tavern

cast:
  keeper:
    name: The Keeper
    portrait: /portraits/aldren.svg   # a file in public/
    alt: "{{ name }}, pouring"        # optional; omit for decorative art
    side: npc                         # npc (left) or you (right)
    voice: talk                       # optional; a key from ApplicationHelper::SOUNDS for the typing blip
  you:
    name: You
    portrait: /portraits/unknown.svg
    side: you

backgrounds:
  bar: /backgrounds/hall.svg

scenes:
  arrival:
    background: bar
    lines:
      - speaker: keeper
        text: You look like you have walked a way, <strong>{{ name }}</strong>.
      - speaker: you
        background: workbench        # optional; moves the scene from here on
        text: Further than I meant to.
    choices:                          # optional; shown after the last line
      - say: A drink, then.
        reply: Sit down before you fall down.
        field: user_calling           # optional: DOM id of a form field to fill
        value: Wayfinder
```

`beats` (single lines the app reaches for on its own) and `fragments` (sentences
it picks between) are both optional. See `onboarding.yml`.

## 2. Play it

```erb
<% script = Dialogue.scenario("tavern").starring(you: { name: "@#{current_user.username}" }) %>
<% cutscene = script.scene("arrival") %>

<%= render Ui::SceneComponent.new(background_url: cutscene.background_url,
      npc: script.character(:keeper), you: script.character(:you)) do |stage| %>
  <% stage.play cutscene, name: "@#{current_user.username}" %>

  <%# optional: what the scene asks for once the talking is done %>
  <% stage.with_prompt do %>
    <%= render Ui::ButtonComponent.new(:primary, size: :lg, label: "Onward", href: root_path) %>
  <% end %>
<% end %>
```

The controller rendering it wants `full_bleed? = true` and `footer? = false`; a
scene is a screen, not a section.

## Notes

- `{{ placeholders }}` come from the bindings passed to `play` / `lines` /
  `beat` / `fragment`, and are escaped. A placeholder nobody filled in raises.
- Markup in the file renders as written. It is source, not user input.
- `starring` recasts a copy, so it is safe per request.
- A name no file uses raises `Dialogue::MissingKey` rather than rendering blank.
- Dev and test re-read the file on every load; production caches it.
- Branching ("say this if X") stays in Ruby. Put the alternatives under
  `fragments` and let the caller choose which one to pass in.
