# frozen_string_literal: true

module Ui
  class TourComponent < BaseComponent
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center",
        body: "In the world of Voyage, you'll help the island villagers by building technical projects for them." },
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center", pose: "sit",
        body: "Collaborate with other voyagers, complete quests for NPCs and trade your winnings for prizes in the Voyage shop." },
      { target: ".quests__task--first", title: "That's one done", place: "left", pose: "cheer",
        body: "You finished the tutorial and earned your first coins. Next up is a real project." },
      { target: ".noticeboard", title: "What everyone's up to", place: "left",
        body: "See what everyone else is building here." },
      { target: ".campaign-summary", title: "Start a campaign", place: "left",
        body: "Campaigns are quest chains tied to a region of the map. Pick a region to start one and ship " \
              "projects for it to earn its reward." },
      { target: ".next-step", title: "Ever unsure what to do?", place: "bottom", pose: "crouch",
        body: "Come back home! This will tell you what you can do next." }
    ].freeze

    FIRST_QUEST_STEP = {
      target: ".quests__task--lit", title: "Your first quest", place: "left", hold: true,
      body: "Complete your first quest by starting your first project."
    }.freeze

    FORM_STEPS = [
      { target: ".the-work", title: "Create your project", place: "bottom",
        require: [ "#project_title", "#project_description" ],
        body: "A name and a short description are enough to start - it doesn't need to be final!" },
      { target: ".time-tracked", title: "Link your project to Hackatime", place: "left",
        body: "We track the time you spend building your project using a plugin called Hackatime." },
      { target: ".hackatime-connect", title: "Connect Hackatime", place: "left", hold: true,
        body: "Click here to connect your Hackatime account to Voyage." },
      { target: ".hackatime-list", title: "Pick your Hackatime projects", place: "left", open: true,
        body: "Once you install Hackatime and start coding, your projects will appear in this list." },
      { target: ".project-save", title: "You're done!", place: "left", hold: true,
        body: "Press Create to make your first project." }
    ].freeze

    TUTORIAL_FORM_STEPS = FORM_STEPS.map do |step|
      next step unless step[:target] == ".the-work"

      step.merge(title: "Name your practice project",
                 body: "Give it any name and a short description. This one is just for the tutorial.")
    end.freeze

    SHIP_STEP = { target: ".project-ship", title: "Ship your project!", place: "bottom",
                  body: "Ship your project when it's in a demoable state! A real human reviewer will check over it." }.freeze

    TUTORIAL_SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom", pose: "crouch",
        body: "Every project gets a page like this. It's where you ship and post updates." },
      { target: ".project-ship", title: "Press Ship to finish", place: "bottom", hold: true,
        body: "Press Ship to finish your tutorial project. Real projects require a few more fields and human review!" }
    ].freeze

    TUTORIAL_DONE_STEPS = [
      { target: ".dock__item--shop", title: "Open the shop", place: "top", hold: true, pose: "crouch-sparkle",
        body: "Tap Shop in the dock to spend the coins you just earned from the tutorial project!" }
    ].freeze

    SHOP_STEPS = [
      { target: ".tutorial-stickers", title: "Spend your coins", place: "bottom", hold: true, pose: "cheer",
        body: "You'll earn coins for every project you ship. Spend them here on items in the shop." }
    ].freeze

    LINKS_STEP = { target: ".project-links-wanted", title: "Open sourcing your project", place: "bottom",
                   body: "Add a GitHub link (or other Git host) and a live demo so a reviewer can actually test out your work." }.freeze

    SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom", pose: "sit",
        body: "Come back here any time to edit it." },
      SHIP_STEP,
      { target: ".band__logo", title: "Next up!", place: "bottom", hold: true,
        body: "Click here to go home." }
    ].freeze

    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Project updates", place: "left", pose: "sit",
        body: "Devlogging means journalling about your progress on your project. It's fully optional! " \
              "Write a few paragraphs about what you built, bugs you ran into, and show off what it looks like!" },
      { target: ".project-devlogs", title: "Project updates", place: "left",
        body: "You can post an update after 3 hours on a project, then once every 8 hours." },
      { target: ".project-devlogs", title: "Project updates", place: "left", pose: "crouch",
        body: "Each approved devlog earns #{LedgerEntry::COIN_VALUES['devlogged']} coins on top of the coins for your hours. Again, devlogging is optional." }
    ].freeze

    SEEN_COLUMNS = { walkthrough: :tour_seen_at, devlog: :devlog_tour_seen_at }.freeze

    # A step's `pose` overrides the pointing pose aimed at its target from where the card ends up.
    POSES = %w[front left right up down crouch crouch-sparkle cheer sit sit-grumpy].freeze

    # Only safe for walks with no `hold` steps, or a hold could be marked seen before the person acts on it.
    MARK_ON_OPEN = %i[devlog].freeze

    def self.show_steps(project, user)
      if project.tutorial?
        return TUTORIAL_SHOW_STEPS if project.draft?
        return user.tutorial_reward_available? ? TUTORIAL_DONE_STEPS : []
      end
      return SHOW_STEPS if project.ready_to_ship?

      SHOW_STEPS.map { |step| step == SHIP_STEP ? LINKS_STEP : step }
    end

    def self.home_steps(user)
      return HOME_STEPS if user.projects.exists?

      HOME_STEPS.map { |step| step[:target] == ".quests__task--first" ? FIRST_QUEST_STEP : step }
    end

    # `skip_url` makes Skip post there instead of ending the walkthrough.
    def initialize(user:, steps: nil, force: false, key: :walkthrough, skip_url: nil)
      @user = user
      @key = SEEN_COLUMNS.key?(key) ? key : :walkthrough
      @steps = steps || self.class.home_steps(user)
      @force = force
      @skip_url = skip_url
    end

    # `force` does not clear the timestamp, which would re-pin the starter quests.
    def render? = @force || @user.public_send(SEEN_COLUMNS.fetch(@key)).nil?

    private

    def guide = @guide ||= Onboarding.script.character(:cecil)

    def payload = @steps.to_json

    def sprites = POSES.index_with { |pose| helpers.image_path("tour/cecil-#{pose}.webp") }.to_json

    def seen_url = helpers.tour_path(key: @key)

    def mark_on_open? = MARK_ON_OPEN.include?(@key)

    def skip_url = @skip_url
  end
end
