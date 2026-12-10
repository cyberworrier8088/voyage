# frozen_string_literal: true

module Ui
  class TourComponent < BaseComponent
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center",
        body: "This is Treasure Island. The villagers are looking for Voyagers to help them on their campaigns!" },
      { target: nil, title: "Treasure Island needs your help!", place: "center", pose: "sit",
        body: "Team up with other voyagers, or work solo, to complete the villagers' campaigns. You'll be rewarded with accessories, merch and coins to spend in the shop!" },
      { target: ".home-book__cover, .journal-open", title: "Open your journal", place: "left", hold: true, await_journal: true,
        body: "Open your Voyage journal to see your progress!" },
      { target: "#home-book-spread", title: "Your journal", place: "left",
        body: "Welcome to your journal! Here you can see your quests and campaign progress." },
      { target: ".quests__task--first", title: "Your first quest", place: "left", hold: true,
        body: "Start your first project to finish your first quest." }
    ].freeze

    FIRST_QUEST_STEP = {
      target: ".quests__task--lit", title: "Your first quest", place: "left", hold: true,
      body: "Start your first project to finish your first quest."
    }.freeze

    PROJECTS_STEPS = [
      { target: ".page-header", title: "The projects page", place: "bottom",
        body: "This is the projects page! You can manage all of your projects here." },
      { target: "a[href='/projects/new']", title: "Start a practice project", place: "bottom", hold: true,
        body: "Make a new practice project by clicking the “start a project” button!" }
    ].freeze

    FORM_STEPS = [
      { target: ".the-work", title: "Create your project", place: "bottom",
        require: [ "#project_title", "#project_description" ],
        body: "All you need is a name and a short description. They don't have to be final!" },
      { target: ".time-tracked", title: "Link your project to Hackatime", place: "left",
        body: "Hackatime is a plugin that tracks the time you spend building your project." },
      { target: ".hackatime-connect", title: "Connect Hackatime", place: "left", open: true,
        body: "Connect Hackatime here, or press Next to do it later. It's optional!" },
      { target: ".hackatime-list", title: "Pick your Hackatime projects", place: "left", open: true,
        body: "After you install Hackatime and start coding, your projects will show up in this list." },
      { target: ".project-save", title: "You're done!", place: "left", hold: true,
        body: "Press Create to make your first project!" }
    ].freeze

    # A Hackatime list that isn't rendered (Hackatime skipped) drops its step.
    TUTORIAL_FORM_STEPS = [
      { target: ".the-work", title: "Name your practice project", place: "bottom",
        require: [ "#project_title", "#project_description" ],
        body: "First, add a name and description to your project. It's just for the tutorial!" },
      { target: ".time-tracked", title: "Link Hackatime", place: "left", open: true,
        body: "Link a Hackatime project to track how long you've spent working on your project." },
      { target: ".hackatime-list", title: "Choose a Hackatime project", place: "left", open: true,
        body: "Choose a Hackatime project to track." },
      { target: ".project-save", title: "Create your practice project", place: "left", hold: true,
        body: "Your first project is ready! Click the button below to create it." }
    ].freeze

    TUTORIAL_SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom", pose: "crouch",
        body: "This is your project's page!" },
      { target: ".project-ship", title: "Ship to finish", place: "bottom", hold: true,
        body: "Click the 'ship' button to finish your project." }
    ].freeze

    TUTORIAL_DONE_STEPS = [
      { target: ".dock__item--shop", title: "Your coins", place: "top", hold: true, pose: "crouch-sparkle",
        body: "You got coins you can use to spend in the shop!" }
    ].freeze

    SHOP_STEPS = [
      { target: ".shop-screen__top", title: "Welcome to the shop", place: "bottom",
        body: "Welcome to the shop! Here you can buy prizes, merch, and goodies." },
      { target: ".tutorial-stickers", title: "Spend your coins", place: "bottom", hold: true, pose: "cheer",
        body: "Your shipped project gave you three coins, just enough to buy these stickers! Click on them to buy it." }
    ].freeze

    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Devlogs", place: "left", pose: "sit",
        body: "Devlogs are journal entries about how your project is going. They're fully optional, but they'll help other Voyagers see what you're working on! " \
              "Write a few paragraphs about what you built and the bugs you ran into, then show off what it looks like." },
      { target: ".project-devlogs", title: "Post often", place: "left",
        body: "Your first devlog can go up any time. After that, each new devlog needs %{hours} more of tracked coding time on the project." },
      { target: ".project-devlogs", title: "What a devlog earns", place: "left", pose: "crouch",
        body: "Approved devlogs earn #{LedgerEntry::COIN_VALUES['devlogged']} coins each. Your hours earn coins too!" }
    ].freeze

    SEEN_COLUMNS = { walkthrough: :tour_seen_at, devlog: :devlog_tour_seen_at }.freeze

    # A step's `pose` overrides the pointing pose aimed at its target from where the card ends up.
    POSES = %w[front left right up down crouch crouch-sparkle cheer sit sit-grumpy].freeze

    # Only safe for walks with no `hold` steps, or a hold could be marked seen before the person acts on it.
    MARK_ON_OPEN = %i[devlog].freeze

    def self.devlog_steps
      hours = Devlog.spell(Devlog.interval_seconds)
      DEVLOG_STEPS.map { |step| step.merge(body: format(step[:body], hours: hours)) }
    end

    # Only the practice project is part of the walk; other projects never show it.
    def self.show_steps(project, user)
      return [] unless project.tutorial?
      return TUTORIAL_SHOW_STEPS if project.draft?

      user.tutorial_reward_available? ? TUTORIAL_DONE_STEPS : []
    end

    # The first-quest step holds on a quest that is already checked off once the person has a project.
    def self.home_steps(user)
      return HOME_STEPS.reject { |step| step[:target] == ".quests__task--first" } if user.projects.exists?

      HOME_STEPS.map { |step| step[:target] == ".quests__task--first" ? FIRST_QUEST_STEP : step }
    end

    # `skip_to` makes Skip a link to that page, where the walk carries on; `skip_method: :post` makes it a POST.
    # `skippable: false` hides Skip and Escape, for a walk with nothing after it to skip to.
    def initialize(user:, steps: nil, force: false, key: :walkthrough, skip_to: nil, skip_method: nil, skippable: true)
      @user = user
      @key = SEEN_COLUMNS.key?(key) ? key : :walkthrough
      @steps = steps || self.class.home_steps(user)
      @force = force
      @skip_to = skip_to
      @skip_method = skip_method
      @skippable = skippable
    end

    # `force` does not clear the timestamp, which would re-pin the starter quests.
    def render? = @force || @user.public_send(SEEN_COLUMNS.fetch(@key)).nil?

    private

    def guide = @guide ||= Onboarding.script.character(:cecil)

    def payload = @steps.to_json

    def sprites = POSES.index_with { |pose| helpers.image_path("tour/cecil-#{pose}.webp") }.to_json

    def seen_url = helpers.tour_path(key: @key)

    def mark_on_open? = MARK_ON_OPEN.include?(@key)

    def skip_to = @skip_to

    def skip_method = @skip_method

    def skippable? = @skippable
  end
end
