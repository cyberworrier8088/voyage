# frozen_string_literal: true

# Development data so the app is worth looking at before any real sign-in
# happens. Idempotent, so safe to re-run.
#
#   bin/rails db:seed
#
# Refuses to run in production: these users have fabricated Hack Club Auth IDs
# and would be indistinguishable from real participants in the admin panel.
abort("Refusing to seed production.") if Rails.env.production?

Setting.current.update!(
  default_hackatime_start_on: 8.weeks.ago.to_date,
  submissions_locked: false
)

def seeded_screenshot
  path = Rails.root.join("db/seeds/placeholder.png")
  return nil unless path.exist?

  { io: File.open(path), filename: "placeholder.png", content_type: "image/png" }
end

# One of each role, so every gate in the app has somebody to open it and
# somebody to be turned away by it.
makers = [
  { name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER", role: :participant },
  { name: "Quirrel",  email: "quirrel@example.com",  slack_id: "U0GATEKEEPER", role: :super_admin },
  { name: "Hornet",   email: "hornet@example.com",   slack_id: "U0NEEDLE", role: :participant },
  { name: "Elderbug", email: "elderbug@example.com", slack_id: "U0DOORWAY", role: :reviewer },
  { name: "Iselda",   email: "iselda@example.com",   slack_id: "U0SHOPKEEP", role: :reviewer }
].map do |attrs|
  User.find_or_initialize_by(hca_id: "ident!seed-#{attrs[:email].split('@').first}").tap do |user|
    user.assign_attributes(attrs.merge(verification_status: "verified", ysws_eligible: true))
    # Established participants: through the way in, character built. Rolled
    # only on first insert, so re-running the seeds does not reshuffle
    # everyone's character sheet.
    if user.new_record?
      user.assign_attributes(Onboarding.random_character
        .merge(Onboarding.random_abilities)
        .merge(onboarding_step: :done))
    end
    user.save!
  end
end

# One account left standing at the door, so the way in can be looked at in
# development without signing up a new identity every time.
User.find_or_initialize_by(hca_id: "ident!seed-newcomer").tap do |user|
  user.assign_attributes(name: "Newcomer", email: "newcomer@example.com",
                         verification_status: "verified", ysws_eligible: true,
                         onboarding_step: :character)
  user.save!
end

by_name = makers.index_by(&:name)

submissions = {
  "Cornifer" => [
    [ "Wayward Compass", "A pocket cartographer that redraws the map as you walk it.", %w[wayward-compass], 41_400 ],
    [ "Lumafly Lantern", "A tiny lamp that follows your cursor across the page.", %w[lantern lantern-web], 7_200 ]
  ],
  "Hornet" => [
    [ "Needle", "A terminal sewing machine for text. Stitches files together.", %w[needle], 18_000 ]
  ]
}

projects = {}

makers.each do |user|
  Array(submissions[user.name]).each do |title, description, links, seconds|
    project = user.projects.find_or_initialize_by(title: title)
    project.description = description
    project.repo_url = "https://github.com/hackclub/#{title.parameterize}"
    project.demo_url = "https://#{title.parameterize}.example.com"
    project.bypass_submission_lock = true
    project.screenshot.attach(seeded_screenshot) if !project.screenshot.attached? && seeded_screenshot
    project.save!
    projects[title] = project

    links.each_with_index do |name, index|
      link = project.hackatime_links.find_or_initialize_by(hackatime_project_name: name)
      link.update!(counted_seconds: (seconds / links.size) + index, counted_at: Time.current)
    end
  end
end

# --- A submission with a life behind it -----------------------------------
#
# The review panel is only interesting once something has been through it, so
# one submission gets the full round trip: shipped, argued over internally,
# sent back, fixed, shipped again, and approved. Built through the real model
# methods rather than by inserting rows, so a broken `decide!` fails the seed
# rather than being papered over by handmade data.
#
# Guarded on the trail being empty, because these steps are the one part of
# this file that is not idempotent: running them twice would leave two
# rejections and two approvals stacked on one project.
compass = projects["Wayward Compass"]

if compass && compass.events.none?
  cornifer = by_name["Cornifer"]
  elderbug = by_name["Elderbug"]
  iselda   = by_name["Iselda"]
  quirrel  = by_name["Quirrel"]

  # Back to square one first. A project seeded before the review panel existed
  # was backfilled straight to `submitted`, and `ship!` quite rightly refuses to
  # ship something that is already in the queue.
  compass.update_columns(status: Project.statuses[:draft], shipped_at: nil)

  compass.ship!(actor: cornifer)

  compass.comment!(actor: elderbug, internal: true,
                   body: "Commit history looks thin for 11 hours. Asking about it before I decide.")
  compass.reject!(reviewer: elderbug,
                  reason: "The demo link 404s for me, and the README does not say how to run it. " \
                          "Fix those two and ship it again — the map redraw itself looks great.")

  # A super admin tidying the record. `Current.actor` is what puts their name
  # on the resulting entry, exactly as it does for a real request.
  Current.actor = quirrel
  compass.bypass_submission_lock = true
  compass.update!(demo_url: "https://wayward-compass.example.com/play")
  Current.actor = nil

  compass.ship!(actor: cornifer)

  compass.comment!(actor: iselda, internal: true,
                   body: "Demo works now. Ran it on Firefox and Chrome, both fine.")
  compass.comment!(actor: elderbug, internal: false,
                   body: "Thanks for the quick turnaround — checking the hours now.")
  compass.approve!(reviewer: iselda,
                   message: "Approved. The incremental redraw is genuinely clever work.",
                   justification: "A pocket map tool, confirmed working on Firefox and Chrome. " \
                                  "78 commits over three weeks, pace consistent with 11.5h. " \
                                  "Demo and README both check out on the second ship. " \
                                  "No hours discounted.")

  # Every entry above was written within the same second. Spread them back over
  # a fortnight so the timeline reads like a history instead of a burst, and do
  # it with `update_all`, since a ProjectEvent is read-only once saved.
  compass.events.oldest_first.each_with_index do |event, index|
    ProjectEvent.where(id: event.id).update_all(created_at: (14 - index).days.ago)
  end
  compass.update_columns(shipped_at: 8.days.ago)
end

# One left in the queue, so the review panel has something to open.
needle = projects["Needle"]
needle.ship!(actor: by_name["Hornet"]) if needle&.draft?

puts "Seeded #{User.count} users and #{Project.count} submissions."
puts "Super admins: #{User.role_super_admin.pluck(:email).join(', ')}"
puts "Reviewers: #{User.role_reviewer.pluck(:email).join(', ')}"
puts "Awaiting review: #{Project.awaiting_review.count}"
