# frozen_string_literal: true

module Ui
  class TourComponent < BaseComponent
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center", pose: "cheer",
        body: "This is Treasure Island! The villagers are looking for help from Voyagers like you!" },

      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center", pose: "sit",
        body: "Complete the villagers' campaigns solo or as a team. You'll be rewarded with accessories, merch and coins to spend in the shop!" },

      { target: ".home-book__cover, .journal-open", title: "Welcome to #{Keep::NAME}", place: "down", hold: true, await_journal: true, mirror: true,
        body: "Open your Voyage journal to get started with your Voyage!" },

      { target: "#home-book-spread", title: "Your journal", place: "right", pose: "right", mirror: true,
        body: "Welcome to your journal! Here you can see your quests, campaigns, and more." },

      { target: ".quests__task--first", title: "Your journal", place: "left", pose: "up", hold: true,
        body: "Start your first quest by making your first project here!" }
    ].freeze

    FIRST_QUEST_STEP = {
      target: ".quests__task--lit", title: "Your journal", place: "left", pose: "up", hold: true,
      body: "Start your first quest by making your first project here!"
    }.freeze

    PROJECTS_STEPS = [
      { target: ".projects-page", title: "The projects page", place: "bottom", pose: "cheer",
        body: "This is the projects page! Here you can manage all of your projects." },

      { target: "a[href='/projects/new']", title: "The projects page", place: "bottom", hold: true, mirror: "true",
        body: "Let's make a new practice project by clicking the button up here!" }
    ].freeze

    FORM_STEPS = [
      { target: ".the-work", title: "Create your project", place: "bottom", pose: "down", mirror: true,
        require: [ "#project_title", "#project_description" ],
        body: "First, add a name and description for your project. You can always change this later!" },

      { target: ".hackatime-connect", title: "Create your project", place: "left", open: true,
        body: "Link a Hackatime project to track how long you've spent working on your project, or press Next to do it later." },

      { target: ".hackatime-list", title: "Create your project", place: "left", open: true,
        body: "After you install Hackatime and start coding, your projects will show up in this list." },

      { target: ".project-save", title: "Create your project", place: "left", hold: true, pose: "sit-grumpy",
        body: "Press Create to make your first project!" }
    ].freeze

    # A Hackatime list that isn't rendered (Hackatime skipped) drops its step.
    TUTORIAL_FORM_STEPS = [
      { target: ".the-work", title: "Create your project", place: "bottom", pose: "down", mirror: true,
        require: [ "#project_title", "#project_description" ],
        body: "First, add a name and description for your project. You can always change this later!" },

      { target: ".time-tracked", title: "Create your project", place: "left", open: true,
        body: "Hackatime is a plugin that tracks the time you spend building your project. Connect it here, or press Next to do it later. It's optional!" },

      { target: ".hackatime-list", title: "Create your project", place: "left", open: true,
        body: "Now choose a Hackatime project to track." },

      { target: ".project-save", title: "Create your project", place: "left", hold: true, pose: "sit-grumpy",
        body: "Your first project is ready! Click the button below to create it." }
    ].freeze

    TUTORIAL_SHOW_STEPS = [
      { target: ".project-status", title: "Your project", place: "bottom", pose: "crouch-sparkle",
        body: "This is your project's page!" },

      { target: ".project-ship", title: "Your project", place: "bottom", hold: true,
        body: "Now that it's finished, click the 'ship' button to finish your project." }
    ].freeze

    TUTORIAL_DONE_STEPS = [
      { target: ".dock__item--shop", title: "Your reward", place: "top", hold: true, pose: "crouch-sparkle",
        body: "Shipping your project earned you coins to spend in the shop. A reviewer would normally check it first, but we've accepted it for you this time, so click Shop." }
    ].freeze

    SHOP_STEPS = [
      { target: ".shop-screen__top", title: "The shop", place: "bottom",
        body: "Welcome to the shop! Here you can buy prizes, merch, and goodies." },
      { target: ".tutorial-stickers", title: "Buy stickers", place: "bottom", hold: true, pose: "cheer",
        body: "Your shipped project earned three coins, just enough for these stickers. Click 'buy stickers' to get them or skip it." }
    ].freeze

    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Devlogs", place: "left", pose: "up",
        body: "Devlogs are short entries for updates in your project! They're optional, but will help other Voyagers see what you're up to!" },
      { target: ".project-devlogs", title: "Devlogs", place: "left",
        body: "You can post a devlog whenever you want! Every 4 hours of coding time it covers earns a coin. Any time left over counts toward your next devlog." },
      { target: ".project-devlogs", title: "Devlogs", place: "left", pose: "crouch",
        body: "Each approved devlog earns 1 coin per 4 hours it covers, up to #{Devlog::MAX_COINS} coins. " \
              "Time past 8 hours in one devlog earns nothing extra. You'll get the coins once your project passes review." }
    ].freeze

    SEEN_COLUMNS = { walkthrough: :tour_seen_at, devlog: :devlog_tour_seen_at }.freeze

    # A step's `pose` overrides the pointing pose aimed at its target from where the card ends up.
    POSES = %w[front left right up down crouch crouch-sparkle cheer sit sit-grumpy].freeze

    # Only safe for walks with no `hold` steps, or a hold could be marked seen before the person acts on it.
    MARK_ON_OPEN = %i[devlog].freeze

    def self.devlog_steps = DEVLOG_STEPS

    def self.island_steps(region_path)
      [ { target: "a.map-region[href='#{region_path}']", title: "Your first island", place: "bottom", pose: "cheer",
          open: true, finish_on_click: true,
          body: "This island just unlocked! Click it to see its campaign, then join solo or with a team." } ]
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
    # `tracked: false` always renders and records nothing; the caller decides when to show it.
    # `start_on` waits for that window event before showing the first step.
    def initialize(user:, steps: nil, force: false, key: :walkthrough, skip_to: nil, skip_method: nil, skippable: true,
                   tracked: true, start_on: nil)
      @user = user
      @key = SEEN_COLUMNS.key?(key) ? key : :walkthrough
      @steps = steps || self.class.home_steps(user)
      @force = force
      @skip_to = skip_to
      @skip_method = skip_method
      @skippable = skippable
      @tracked = tracked
      @start_on = start_on
    end

    # `force` does not clear the timestamp, which would re-pin the starter quests.
    def render? = !@tracked || @force || @user.public_send(SEEN_COLUMNS.fetch(@key)).nil?

    private

    def guide = @guide ||= Onboarding.script.character(:cecil)

    def payload = @steps.to_json

    def sprites = POSES.index_with { |pose| helpers.image_path("tour/cecil-#{pose}.webp") }.to_json

    def seen_url = @tracked ? helpers.tour_path(key: @key) : ""

    def mark_on_open? = MARK_ON_OPEN.include?(@key)

    def skip_to = @skip_to

    def start_on = @start_on

    def skip_method = @skip_method

    def skippable? = @skippable
  end
end
