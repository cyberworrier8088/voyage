# frozen_string_literal: true

module Ui
  class TourComponent < BaseComponent
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center",
        body: "In the world of Voyage, you'll help <PLACEHOLDER> by building technical projects." \
              "Collaborate with other voyagers, complete quests for NPCs and trade your winnings for prizes in the Voyage shop." },
      { target: ".quests__task--first", title: "That's one done", place: "left",
        body: "You've already finished your first quest - the tutorial! Each quest you complete also earns you coins." },
      { target: ".quests", title: "Your quests", place: "left",
        body: "Finish more of these to get more coins." },
      { target: ".sidebar", title: "Getting around", place: "right",
        body: "Use these to navigate around Voyage." },
      { target: ".noticeboard", title: "What everyone's up to", place: "left",
        body: "See what everyone else is building here." },
      { target: ".next-step", title: "Ever unsure what to do?", place: "bottom",
        body: "Check here. It'll always tell you what's next for you." }
    ].freeze

    FIRST_QUEST_STEP = {
      target: ".quests__task--lit", title: "Your first quest", place: "left", hold: true,
      body: "Complete your first quest by starting your first project."
    }.freeze

    FORM_STEPS = [
      { target: ".the-work", title: "Name it", place: "bottom",
        require: [ "#project_title", "#project_description" ],
        hint: "Add a title and description first.",
        body: "A name and a short description are enough to start - it doesn't need to be final!" },
      { target: ".time-tracked", title: "What is Hackatime?", place: "left",
        body: "We track the time you spend building using a plugin called Hackatime.." },
      { target: ".hackatime-connect", title: "Connect Hackatime", place: "left", hold: true,
        body: "Click here to connect your Hackatime account to Voyage." },
      { target: ".hackatime-list", title: "Pick your Hackatime projects", place: "left", open: true,
        body: "Once you install Hackatime and start coding, your projects will appear in this list." },
      { target: ".project-submit", title: "You're done!", place: "left", hold: true,
        body: "Press Create to make your first project." }
    ].freeze

    SHIP_STEP = { target: ".project-ship", title: "Ship your project!", place: "bottom",
                  body: "Ship your project when it's in a demoable state! A real human reviewer will check over it." }.freeze

    LINKS_STEP = { target: ".project-links-wanted", title: "Open sourcing your project", place: "bottom",
                   body: "Add a GitHub link (or other Git host) and a live demo so a reviewer can actually test out your work." }.freeze

    SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom",
        body: "Come back here any time to edit it." },
      SHIP_STEP,
      { target: ".sidebar__logo", title: "Next up!", place: "right", hold: true,
        body: "Click here to go home." }
    ].freeze

    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Project updates", place: "left",
        body: "Devlogging means journalling about your progress on your project. It's fully optional!" \
              "Write a few paragraphs about what you built, bugs you ran into, and show off what it looks like!" },
      { target: ".project-devlogs", title: "Project updates", place: "left",
        body: "You can post an update after 3 hours on a project, then once every 8 hours. " },
      { target: ".project-devlogs", title: "Project updates", place: "left",
        body: "You'll get coins for every approved devlog! Again, devlogging is optional." }
    ].freeze

    SEEN_COLUMNS = { walkthrough: :tour_seen_at, devlog: :devlog_tour_seen_at }.freeze

    # Only safe for walks with no `hold` steps, or a hold could be marked seen before the person acts on it.
    MARK_ON_OPEN = %i[devlog].freeze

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

    # `force` does not clear the timestamp, which would re-pin the starter quests.
    def render? = @force || @user.public_send(SEEN_COLUMNS.fetch(@key)).nil?

    private

    def payload = @steps.to_json

    def seen_url = helpers.tour_path(key: @key)

    def mark_on_open? = MARK_ON_OPEN.include?(@key)
  end
end
