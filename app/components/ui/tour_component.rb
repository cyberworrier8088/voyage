# frozen_string_literal: true

module Ui
  class TourComponent < BaseComponent
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center",
        body: "This is Treasure Island. The villagers are looking for Voyagers to help them on their campaigns!" },
      { target: nil, title: "Treasure Island needs your help!", place: "center", pose: "sit",
        body: "Team up with other voyagers, or work solo, to complete the villagers' campaigns. You'll be rewarded with accessories, merch and coins to spend in the shop!" },
      { target: ".home-book__cover, .journal-open", title: "Open your journal", place: "left", hold: true, await_journal: true,
        body: "Your Voyage Journal stores your quests and progress in Treasure Island!" },
      { target: ".campaign-summary li[data-region=\"#{WorldMap.region_id("quicksand-island")}\"]", title: "Start a campaign", place: "left",
        body: "First up: start this campaign and finish it to earn gifts and prizes from them along the way" },
      { target: ".quests__task--first", title: "First quest done!", place: "left", pose: "cheer",
        body: "You finished the tutorial and earned your first coins! Now start a real project." },
      { target: ".next-step", title: "Ever unsure what to do?", place: "bottom", pose: "crouch",
        body: "Come back home and check out the next steps if you're ever confused :)" }
    ].freeze

    FIRST_QUEST_STEP = {
      target: ".quests__task--lit", title: "Your first quest", place: "left", hold: true,
      body: "Start your first project to finish your first quest."
    }.freeze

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

    TUTORIAL_FORM_STEPS = FORM_STEPS.map do |step|
      next step unless step[:target] == ".the-work"

      step.merge(title: "Name your practice project",
                 body: "Name it anything and add a short description. It's just for the tutorial!")
    end.freeze

    SHIP_STEP = { target: ".project-ship", title: "Ship your project!", place: "bottom",
                  body: "Ready to demo? Ship it, then a reviewer will check it over!" }.freeze

    TUTORIAL_SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom", pose: "crouch",
        body: "Every project has its own page for posting updates about what you're making!" },
      { target: ".project-ship", title: "Press Ship to finish", place: "bottom", hold: true,
        body: "Real projects have a few more fields to fill in. A person reviews them too." }
    ].freeze

    TUTORIAL_DONE_STEPS = [
      { target: ".dock__item--shop", title: "Open the shop", place: "top", hold: true, pose: "crouch-sparkle",
        body: "You earned a few coins from the tutorial project! Tap Shop in the dock to spend them." }
    ].freeze

    SHOP_STEPS = [
      { target: ".tutorial-stickers", title: "Spend your coins", place: "bottom", hold: true, pose: "cheer",
        body: "Every project you ship earns coins. This is where you spend them on items in the shop!" }
    ].freeze

    LINKS_STEP = { target: ".project-links-wanted", title: "Open sourcing your project", place: "bottom",
                   body: "Add a GitHub link (or other Git host) and a live demo. Reviewers will check over it to test your project, so make sure it's complete!" }.freeze

    SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom", pose: "sit",
        body: "You can come back and edit it any time." },
      SHIP_STEP,
      { target: ".band__logo", title: "Next up!", place: "bottom", hold: true,
        body: "Click here to go home." }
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
