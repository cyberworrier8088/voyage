# frozen_string_literal: true

module Ui
  # Steps are addressed by CSS selector rather than by a `data-tour` attribute
  # planted in six components, so the whole tour reads in one file. The
  # controller drops a step whose target is not on the page.
  class TourComponent < BaseComponent
    # Step keys: `target` a CSS selector (nil centres the card), `title`,
    # `body`, `place` ("bottom", "left", "right"; flips if there is no room),
    # `hold` removes Skip, Next and Escape so the only way on is to do the
    # thing, `require` is a list of field selectors that must be filled before
    # Next comes back, with `hint` as the line that says so, and `open` lets
    # clicks and scrolls through to the target underneath.
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}!", place: "center",
        body: "This is a program and role-playing game (RPG) where you can earn cool " \
              "prizes for building cool things." },
      { target: ".quests__task--first", title: "That's one done", place: "left",
        body: "You've completed your first quest! Finish a quest, and you earn coins " \
              "(our currency!)." },
      { target: ".quests", title: "Your quests", place: "left",
        body: "Earn coins to spend on cool IRL prizes by completing more!" },
      { target: ".sidebar", title: "Getting around", place: "right",
        body: "Your projects, inventory and the leaderboard live here. Some unlock once " \
              "you've shipped something." },
      { target: ".noticeboard", title: "What everyone's up to", place: "left",
        body: "See what everyone else is building here." },
      { target: ".account", title: "Your profile", place: "left",
        body: "This is public by default! Send the link to anyone you want to show your work to." },
      { target: ".menu-bar", title: "Settings and updates", place: "left",
        body: "News, help and your settings are in these three buttons." },
      { target: ".next-step", title: "Ever unsure what to do?", place: "bottom",
        body: "Check here! It'll always tell you what's next for you." }
    ].freeze

    # For somebody who reached /home without making anything: held, so the
    # only way on is to press the quest.
    FIRST_QUEST_STEP = {
      target: ".quests__task--lit", title: "Your first quest", place: "left", hold: true,
      body: "Complete your first quest by starting your first project."
    }.freeze

    # The first leg, on the new submission form.
    FORM_STEPS = [
      { target: ".the-work", title: "Name it", place: "bottom",
        require: [ "#project_title", "#project_description" ],
        hint: "Create your first project.",
        body: "A name and a short description is enough to start - it doesn't need to be final!" },
      { target: ".proof-of-work", title: "What is Hackatime?", place: "left",
        body: "Hackatime is an editor plugin that tracks how long you spend coding. Your hours " \
              "show up here on their own." },
      { target: ".hackatime-connect", title: "Connect Hackatime", place: "left", hold: true,
        body: "Click here to connect your Hackatime account to Voyage." },
      # Swaps with the step above once Hackatime connects; see
      # `tour_controller.js#rebuild`.
      { target: ".hackatime-list", title: "Pick your Hackatime projects", place: "left", open: true,
        body: "Once you start coding, your projects will appear in this list!" },
      { target: ".project-submit", title: "You're done!", place: "left", hold: true,
        body: "Press Create to make your first project." }
    ].freeze

    # The middle leg, on the project's own page, ending on the way back home.
    SHIP_STEP = { target: ".project-ship", title: "Ship it when it's built", place: "bottom",
                  body: "Not yet! Press this once you've built it and a reviewer will take a look." }.freeze

    # The same beat of the walk when the ship button is not there to point at.
    # A first project is written from its title and description, so this is the
    # usual case rather than the exception.
    LINKS_STEP = { target: ".project-links-wanted", title: "Two links to add", place: "bottom",
                   body: "A reviewer needs somewhere to look. Add a repository and a demo, " \
                         "and the ship button appears up there." }.freeze

    SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom",
        body: "Come back here any time to edit it. Nobody else can see it yet!" },
      SHIP_STEP,
      { target: ".sidebar__home", title: "One more thing", place: "right", hold: true,
        body: "Click here to go home." }
    ].freeze

    # The second walk, on a submission's own page, once the first one is done.
    # Every step says "optional" in one form or another: the feature is worth
    # coins and costs nothing to ignore, and somebody who reads this as a
    # requirement has been told the opposite of the rule.
    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Devlogs", place: "left",
        body: "Optional, and worth coins. Write a few lines on what you have built, and a " \
              "reviewer reads it with the submission." },
      { target: ".project-devlogs", title: "One every eight hours", place: "left",
        body: "A devlog opens after three tracked hours on a submission, and the next one " \
              "after another eight. More hours never pay more, only sooner." },
      { target: ".project-devlogs", title: "Paid with the submission", place: "left",
        body: "The coins land when a reviewer approves the whole submission. Nothing is ever " \
              "taken away for one that is rejected." }
    ].freeze

    # Which timestamp on the user says this walk has been seen. One column per
    # walk rather than a set of keys in one: a walk is added by adding a column,
    # and nothing has to parse anything.
    SEEN_COLUMNS = { walkthrough: :tour_seen_at, devlog: :devlog_tour_seen_at }.freeze

    # Walks that record themselves the moment they are on screen rather than
    # when somebody presses Done. The walkthrough cannot: it holds on steps
    # whose way forward is a page change, and a walk marked seen on arrival
    # would be a walk that never survives its own first step. This one points
    # at one panel and holds on nothing, so being shown it is the whole of it,
    # and navigating away is a person who has read it, not one who has lost it.
    MARK_ON_OPEN = %i[devlog].freeze

    # A step whose target is not on the page is a step the walk drops, so the
    # second one is chosen by what the page is actually offering.
    def self.show_steps(project)
      return SHOW_STEPS if project.ready_to_ship?

      SHOW_STEPS.map { |step| step == SHIP_STEP ? LINKS_STEP : step }
    end

    def self.home_steps(user)
      return HOME_STEPS if user.projects.exists?

      HOME_STEPS.map { |step| step[:target] == ".quests__task--first" ? FIRST_QUEST_STEP : step }
    end

    def initialize(user:, steps: nil, force: false, key: :walkthrough)
      @user = user
      @key = SEEN_COLUMNS.key?(key) ? key : :walkthrough
      @steps = steps || self.class.home_steps(user)
      @force = force
    end

    # `force` is the Settings panel asking for it again. It deliberately does
    # not clear the timestamp, which would re-pin the starter quests.
    def render? = @force || @user.public_send(SEEN_COLUMNS.fetch(@key)).nil?

    private

    def payload = @steps.to_json

    def seen_url = helpers.tour_path(key: @key)

    def mark_on_open? = MARK_ON_OPEN.include?(@key)
  end
end
