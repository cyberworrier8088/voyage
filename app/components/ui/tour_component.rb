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
    STEPS = [
      { target: ".next-step", title: "Start here", place: "bottom",
        body: "One thing to do, always. It changes as you go." },
      { target: ".rail", title: "Everywhere else", place: "right",
        body: "Submissions, inventory, skills and standings." },
      { target: ".charter", title: "The charter", place: "left",
        body: "Your checklist for the program. Tick these off." },
      { target: ".hall", title: "The hall", place: "left",
        body: "What everybody else just did." },
      { target: ".account", title: "Your page", place: "left",
        body: "Your public profile, at /u/ and your name." },
      { target: ".menu-bar", title: "Settings", place: "left",
        body: "Animation, sound, visibility and the way out." }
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
