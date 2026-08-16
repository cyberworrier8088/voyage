# frozen_string_literal: true

module Ui
  # The one-time walk round the home screen: a hole cut in a dark overlay over
  # the thing being talked about, and a short line about it.
  #
  # Steps are addressed by CSS selector rather than by a `data-tour` attribute
  # planted in six components. Both rot when the markup moves; a selector at
  # least keeps the whole tour in one file where it can be read in one go, and
  # the controller drops a step whose target is not on the page.
  #
  # Every line is one sentence. A tour that has to be read is a tour that gets
  # skipped.
  class TourComponent < BaseComponent
    # This is the file to edit to change what the walkthrough says. Each entry
    # is: `target` a CSS selector on /home (or nil for a card in the middle of
    # the screen), `title` the bold line, `body` the sentence under it, `place`
    # which side of the target the card prefers ("bottom", "left" or "right",
    # and it flips itself up if there is no room), `hold` which takes the way
    # past a step away: no Skip, no Next and no Escape, so the only way on is
    # to do the thing the card is pointing at, and `require`, a list of field
    # selectors that must have something typed in them before Next comes back,
    # with `hint` as the line that says so. Add, remove or reorder; the counter
    # and the buttons follow the list.
    #
    # Written as somebody standing next to you pointing at things. Say what it
    # is and what it is for, in words anybody would use: "quests" and
    # "leaderboard" mean something on sight, and the names the rest of this app
    # once used for them did not.
    #
    # The walk round /home, in the order the eye should travel: the hello, the
    # quest they have just done, the two boards, the places to go, the corners,
    # and last of all the one card that answers "what now".
    #
    # Second is a payoff, not an instruction. By the time anybody sees /home
    # they have been through the way in and made a project, so the board opens
    # with that quest already ticked, and the walkthrough says so before it
    # asks for anything else.
    HOME_STEPS = [
      # `target: nil` means the card sits in the middle of the screen with no
      # hole cut behind it. The hello has nothing to point at yet.
      { target: nil, title: "Welcome to #{Keep::NAME}!", place: "center",
        body: "This is a program and role-playing game (RPG) where you can earn cool " \
              "prizes for building cool things." },
      { target: ".charter__task--first", title: "That's one done", place: "left",
        body: "You've completed your first quest! Finish a quest, and you earn coins " \
              "(our currency!)." },
      { target: ".charter", title: "Your quests", place: "left",
        body: "Earn coins to spend on cool IRL prizes by completing more!" },
      { target: ".rail", title: "Getting around", place: "right",
        body: "Your projects, inventory and the leaderboard live here. Some unlock once " \
              "you've shipped something." },
      { target: ".hall", title: "What everyone's up to", place: "left",
        body: "See what everyone else is building here." },
      { target: ".account", title: "Your profile", place: "left",
        body: "This is public by default! Send the link to anyone you want to show your work to." },
      { target: ".menu-bar", title: "Settings and updates", place: "left",
        body: "News, help and your settings are in these three buttons." },
      # Last on purpose. It is the one thing worth remembering out of all of
      # this, so it is the thing said as the overlay goes away.
      { target: ".next-step", title: "Ever unsure what to do?", place: "bottom",
        body: "Check here! It'll always tell you what's next for you." }
    ].freeze

    # The fallback for somebody who reached /home without making anything:
    # they skipped the form, or typed the address. The board still has the
    # quest on it, so the walkthrough points at it and holds. No Skip, no Next
    # and no Escape, so the only way on is to press it. See
    # `tour_controller.js`.
    FIRST_QUEST_STEP = {
      target: ".charter__task--lit", title: "Your first quest", place: "left", hold: true,
      body: "Complete your first quest by starting your first project."
    }.freeze

    # The first leg, on the new submission form, for somebody who has just been
    # handed here by the last scene of the way in. The first project is the only one
    # anybody gets shown round, so these point at the things a newcomer cannot
    # guess: what to write, what Hackatime is, and that connecting it is a
    # five-second job rather than a commitment.
    #
    # Two of these will not let go. `require` is a list of fields that have to
    # have something in them before Next comes back, and `hold` is the step
    # whose only way on is to press what it is pointing at. Both leave the page
    # clickable underneath, because on both of them the work is down there.
    FORM_STEPS = [
      { target: ".the-work", title: "Name it", place: "bottom",
        require: [ "#project_title", "#project_description" ],
        hint: "Create your first project.",
        body: "A name and a short description is enough to start - it doesn't need to be final!" },
      { target: ".proof-of-work", title: "What is Hackatime?", place: "left",
        body: "Hackatime is an editor plugin that tracks how long you spend coding. Your hours " \
              "show up here on their own." },
      # Dropped automatically for anybody already connected, because the button
      # it points at is not on the page for them.
      { target: ".hackatime-connect", title: "Connect Hackatime", place: "left", hold: true,
        body: "Click here to connect your Hackatime account to Voyage." },
      # The other half of that pair, and the reason the walk can be rebuilt
      # while it is running: this one is not on the page until Hackatime is
      # connected, and the step above is not on it afterwards. `open` because
      # the whole step is asking them to use the thing it is pointing at, and
      # the shade swallows a scroll as readily as a click.
      { target: ".hackatime-list", title: "Pick your Hackatime projects", place: "left", open: true,
        body: "Once you start coding, your projects will appear in this list!" },
      # Held as well: the point of this whole leg is that a project exists at
      # the end of it. Pressing Submit is what carries them to the map, where
      # the rest of the walkthrough is waiting.
      { target: ".project-submit", title: "You're done!", place: "left", hold: true,
        body: "Press Create to make your first project." }
    ].freeze

    # The middle leg, on the project's own page, for the minute after it was
    # made. It answers the two questions somebody has the moment they land
    # here: what is this page, and what happens now. Then it hands them to the
    # map, where the board is waiting with the quest ticked.
    SHOW_STEPS = [
      { target: ".project-status", title: "Your project's page", place: "bottom",
        body: "Come back here any time to edit it. Nobody else can see it yet!" },
      { target: ".project-ship", title: "Ship it when it's built", place: "bottom",
        body: "Not yet! Press this once you've built it and a reviewer will take a look." },
      # Held: the walk is not over, and the rest of it is on the map.
      { target: ".rail__home", title: "One more thing", place: "right", hold: true,
        body: "Click here to go home." }
    ].freeze

    # The home walk, with the quest step that suits where they actually are:
    # the payoff for somebody who has just built something, and the old hold
    # for somebody who has not.
    def self.home_steps(user)
      return HOME_STEPS if user.projects.exists?

      HOME_STEPS.map { |step| step[:target] == ".charter__task--first" ? FIRST_QUEST_STEP : step }
    end

    def initialize(user:, steps: nil, force: false)
      @user = user
      @steps = steps || self.class.home_steps(user)
      @force = force
    end

    # Once, and only for somebody who has never been shown round. The column
    # is on the user rather than in localStorage because "has this person been
    # shown how this works" is a fact about them, not about a browser.
    #
    # `force` is the Settings panel asking for it again. It does not clear the
    # column: that would put the two starter quests back on the board and offer
    # to walk them through making a project they have already made.
    def render? = @force || @user.tour_seen_at.nil?

    private

    # One JSON blob rather than six blocks of markup, because the controller
    # places these one at a time and never draws more than one.
    def payload = @steps.to_json
  end
end
