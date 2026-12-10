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
      { target: ".dock__item--shop", title: "The shop", place: "top",  pose: "crouch",
        body: "By shipping your project, you get coins to spend in the shop!" },

      { target: ".dock__item--shop", title: "The shop", place: "top", hold: true, pose: "crouch-sparkle",
        body: "Normally, you'll need to wait for a reviewer to verify your project, but just for this tutorial we've automatically accepted it for you!" }
    ].freeze

    SHOP_STEPS = [
      { target: ".shop-screen__top", title: "The shop", place: "bottom",
        body: "Welcome to the shop! Here you can buy prizes, merch, and goodies." },
      { target: ".tutorial-stickers", title: "The shop", place: "bottom", hold: true, pose: "cheer",
        body: "Your shipped project gave you three coins, just enough to buy these stickers! Click on them to buy it." }
    ].freeze

    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Devlogs", place: "left", pose: "up",
        body: "Devlogs are short entries for updates in your project! They're optional, but will help other Voyagers see what you're up to!" },
      { target: ".project-devlogs", title: "Devlogs", place: "left",
        body: "Your first devlog can record as many hours as you'd like! After that, you can only make a devlog every %{hours} worked on your project." },
      { target: ".project-devlogs", title: "Devlogs", place: "left", pose: "crouch",
        body: "You get #{LedgerEntry::COIN_VALUES['devlogged']} coins for every approved devlog you make, on top of your project's working time payout!" }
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
