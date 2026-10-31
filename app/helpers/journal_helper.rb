# frozen_string_literal: true

module JournalHelper
  BOX_PATHS = [
    "M2 3c5-1 11-1 16 0 1 5 0 10 0 15-5 1-11 1-16 0-1-5-1-10 0-15",
    "M3 2c4 0 10 1 15 1 0 5 1 10 0 15-6 0-10 1-15 0 0-6-1-11 0-16",
    "M2 2c6 1 11 0 16 1 1 4 1 10 0 15-5-1-10 0-16 0 1-5 0-11 0-16",
    "M3 3c5-1 10 0 15-1 0 5 1 11 0 16-6 0-11 1-16 0 0-5 0-10 1-15"
  ].freeze

  CIRCLE_PATHS = [
    "M7 4c10-4 26-3 30 3 4 7-3 14-17 14C7 21 1 16 3 10c1-3 4-5 9-6",
    "M30 3C18 0 4 4 3 12s10 10 20 9 16-5 14-11c-1-4-6-6-12-6",
    "M10 3c9-2 25-1 27 6 2 8-8 12-18 12S2 18 3 11c1-5 6-7 11-7"
  ].freeze

  TICK_PATH = "M4 10l4 6 11-15"

  def journal_checkbox(index:, done:)
    tag.svg(class: "journal-box", viewBox: "0 0 20 20", role: "img", aria: { label: done ? "Done" : "Not done" }) do
      safe_join([ tag.path(d: BOX_PATHS[index % BOX_PATHS.size]),
                  (tag.path(d: TICK_PATH, class: "journal-box__tick") if done) ].compact)
    end
  end

  def journal_circle(index:)
    tag.svg(class: "journal-circle", viewBox: "0 0 40 24", preserveAspectRatio: "none", aria: { hidden: true }) do
      tag.path(d: CIRCLE_PATHS[index % CIRCLE_PATHS.size])
    end
  end
end
