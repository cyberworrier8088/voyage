# frozen_string_literal: true

module Ui
  class TourComponent < BaseComponent
    HOME_STEPS = [
      { target: nil, title: "Welcome to #{Keep::NAME}", place: "center",
        body: "Build something real and earn coins for it. Spend the coins " \
              "on prizes here. It plays like an RPG." },
      { target: ".quests__task--first", title: "That's one done", place: "left",
        body: "You've already finished your first quest. Each one pays out coins." },
      { target: ".quests", title: "Your quests", place: "left",
        body: "Finish more of these to earn more coins." },
      { target: ".sidebar", title: "Getting around", place: "right",
        body: "Your projects, inventory and the leaderboard live here. The leaderboard " \
              "unlocks once a submission of yours is approved." },
      { target: ".noticeboard", title: "What everyone's up to", place: "left",
        body: "See what everyone else is building here." },
      { target: ".account", title: "Your profile", place: "left",
        body: "This is public by default. Send the link to anyone you want to show your work to." },
      { target: ".menu-bar", title: "Settings and updates", place: "left",
        body: "News, help and your settings are in these three buttons." },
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
        body: "A name and a short description are enough to start. It doesn't need to be final." },
      { target: ".time-tracked", title: "What is Hackatime?", place: "left",
        body: "Hackatime is an editor plugin that tracks how long you spend coding. Your hours " \
              "show up here on their own." },
      { target: ".hackatime-connect", title: "Connect Hackatime", place: "left", hold: true,
        body: "Click here to connect your Hackatime account to Voyage." },
      { target: ".hackatime-list", title: "Pick your Hackatime projects", place: "left", open: true,
        body: "Once you start coding, your projects will appear in this list." },
      { target: ".project-submit", title: "You're done", place: "left", hold: true,
        body: "Press Create to make your first project." }
    ].freeze

    SHIP_STEP = { target: ".project-ship", title: "Submit when you're ready", place: "bottom",
                  body: "Press this to ship your project. A reviewer, a real person, will check it." }.freeze

    LINKS_STEP = { target: ".project-links-wanted", title: "Two links to add", place: "bottom",
                   body: "Add a GitHub link and a live demo so a reviewer can check your work. " \
                         "Then you can submit." }.freeze

    SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom",
        body: "Come back here any time to edit it. Nobody else can see it yet." },
      SHIP_STEP,
      { target: ".sidebar__home", title: "One more thing", place: "right", hold: true,
        body: "Click here to go home." }
    ].freeze

    DEVLOG_STEPS = [
      { target: ".project-devlogs", title: "Project updates", place: "left",
        body: "Optional, but each approved one earns coins. " \
              "Write a few lines about what you built." },
      { target: ".project-devlogs", title: "One every eight hours", place: "left",
        body: "You can post an update after 3 hours on a project, then every 8 hours. " \
              "More hours don't earn more. They just unlock the next update sooner." },
      { target: ".project-devlogs", title: "Paid together", place: "left",
        body: "You get the coins when your project is approved. " \
              "Nothing is taken away if an update is rejected." }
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
