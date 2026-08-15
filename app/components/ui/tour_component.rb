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
    # In the order the eye should travel: the thing to do, the places to go,
    # the two boards, then the two corners. `place` is which side of the
    # target the card prefers.
    #
    # This is the file to edit to change what the walkthrough says. Each entry
    # is: `target` a CSS selector on /home (or nil for a card in the middle of
    # the screen), `title` the bold line, `body` the sentence under it, `place`
    # which side of the target the card prefers ("bottom", "left" or "right",
    # and it flips itself up if there is no room), and `hold` which takes the
    # way past a step away: no Skip, no Next and no Escape, so the only way on
    # is to do the thing the card is pointing at. Add, remove or reorder; the
    # counter and the buttons follow the list.
    #
    # Written as somebody standing next to you pointing at things. Say what it
    # is and what it is for, in words anybody would use: "quests" and
    # "leaderboard" mean something on sight, and the names the rest of this app
    # once used for them did not.
    STEPS = [
      # `target: nil` means the card sits in the middle of the screen with no
      # hole cut behind it. The hello has nothing to point at yet.
      { target: nil, title: "Welcome to #{Keep::NAME}!", place: "center",
        body: "This is a program and role-playing game (RPG) where you can earn cool " \
              "prizes for building cool things." },
      { target: ".next-step", title: "Not sure what to do?", place: "bottom",
        body: "Check here! It'll tell you what's next for you." },
      { target: ".rail", title: "Getting around", place: "right",
        body: "Check this sidebar to see your projects, your Voyage inventory and the leaderboard." \
              "A couple are locked until you progress further." },
      { target: ".charter", title: "Your quests", place: "left",
        body: "Earn coins (our currency!) by completing quests!" },
      { target: ".hall", title: "What everyone's up to", place: "left",
        body: "Every time somebody ships or gets approved, it shows up here. Check out what other people are building!" },
      { target: ".account", title: "Your profile", place: "left",
        body: "This is public by default! Send the link to anyone you want to show your work to." },
      { target: ".menu-bar", title: "Nearly there", place: "left",
        body: "See updates and edit settings on the website." },
      # `hold: true` is the one step with no way past it but doing the thing.
      # No Skip, no Next, no Escape: Aldren just handed them this quest by
      # name, and a tour that ends by pointing at it and then letting them
      # wander off has handed them nothing. See `tour_controller.js`.
      { target: ".charter__task--lit", title: "Your first quest", place: "left", hold: true,
        body: "This one is already yours. Press it and let's start your first project." }
    ].freeze

    # The second leg, on the new submission form, for somebody who has just
    # been walked here from the board. The first project is the only one
    # anybody gets shown round, so these point at the two things a newcomer
    # cannot guess: what to write, and what Hackatime is for.
    FORM_STEPS = [
      { target: "#project_title", title: "Name it", place: "bottom",
        body: "A name and a sentence is enough to start. You can change both later." },
      { target: ".proof-of-work", title: "What is Hackatime?", place: "left",
        body: "Hackatime is a plugin for your editor that counts the time you spend building. " \
              "Install it, start working, and the hours turn up here on their own. " \
              "You can link it later, once there is time to link." },
      { target: ".project-submit", title: "That's it", place: "left",
        body: "Save it and it is yours as a draft. Nobody reads it until you ship it." }
    ].freeze

    def initialize(user:, steps: STEPS)
      @user = user
      @steps = steps
    end

    # Once, and only for somebody who has never been shown round. The column
    # is on the user rather than in localStorage because "has this person been
    # shown how this works" is a fact about them, not about a browser.
    def render? = @user.tour_seen_at.nil?

    private

    # One JSON blob rather than six blocks of markup, because the controller
    # places these one at a time and never draws more than one.
    def payload = @steps.to_json
  end
end
