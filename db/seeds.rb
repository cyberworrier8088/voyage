# frozen_string_literal: true

# Skipped in production: these users have fabricated Hack Club Auth IDs, indistinguishable from real ones.
# A skip rather than an abort, because db:prepare seeds a fresh database on first boot.
if Rails.env.production?
  warn "Skipping seeds in production."
  return
end

Setting.current.update!(
  default_hackatime_start_on: 8.weeks.ago.to_date,
  submissions_locked: false
)

def seeded_screenshot
  path = Rails.root.join("db/seeds/placeholder.png")
  return nil unless path.exist?

  { io: File.open(path), filename: "placeholder.png", content_type: "image/png" }
end

makers = [
  { name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER", role: :participant },
  { name: "Quirrel",  email: "quirrel@example.com",  slack_id: "U0GATEKEEPER", role: :super_admin },
  { name: "Hornet",   email: "hornet@example.com",   slack_id: "U0NEEDLE", role: :participant },
  { name: "Elderbug", email: "elderbug@example.com", slack_id: "U0DOORWAY", role: :reviewer },
  { name: "Iselda",   email: "iselda@example.com",   slack_id: "U0SHOPKEEP", role: :reviewer },
  { name: "Myla",     email: "myla@example.com",     slack_id: "U0CRYSTAL", role: :participant }
].map do |attrs|
  User.find_or_initialize_by(hca_id: "ident!seed-#{attrs[:email].split('@').first}").tap do |user|
    user.assign_attributes(attrs.merge(verification_status: "verified", ysws_eligible: true))
    if user.new_record?
      user.assign_attributes(username: attrs[:name].downcase, onboarding_step: :done)
    end
    user.save!
  end
end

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
    [ "Lumafly Lantern", "A tiny lamp that follows your cursor across the page.", %w[lantern lantern-web], 32_400 ]
  ],
  "Hornet" => [
    [ "Needle", "A terminal sewing machine for text. Stitches files together.", %w[needle], 30_600 ]
  ],
  "Myla" => [
    [ "Crystal Heart", "A rhythm game where every note is a pickaxe swing.", %w[crystal-heart], 61_200 ]
  ]
}

projects = {}

makers.each do |user|
  Array(submissions[user.name]).each do |title, description, links, seconds|
    project = user.projects.find_or_initialize_by(title: title)
    project.description = description
    project.repo_url = "https://github.com/hackclub/#{title.parameterize}"
    project.demo_url = "https://#{title.parameterize}.example.com"
    project.project_type = :software
    project.platforms = %w[web]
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

compass = projects["Wayward Compass"]

if compass && compass.events.none?
  cornifer = by_name["Cornifer"]
  elderbug = by_name["Elderbug"]
  iselda   = by_name["Iselda"]
  quirrel  = by_name["Quirrel"]

  compass.update_columns(status: Project.statuses[:draft], shipped_at: nil)

  compass.ship!(actor: cornifer)

  compass.comment!(actor: elderbug, internal: true,
                   body: "Commit history looks thin for 11 hours. Asking about it before I decide.")
  compass.reject!(reviewer: elderbug,
                  reason: "The demo link 404s for me, and the README does not say how to run it. " \
                          "Fix those two and ship it again. The map redraw itself looks great.")

  Current.actor = quirrel
  compass.bypass_submission_lock = true
  compass.update!(demo_url: "https://wayward-compass.example.com/play")
  Current.actor = nil

  compass.ship!(actor: cornifer)

  compass.comment!(actor: iselda, internal: true,
                   body: "Demo works now. Ran it on Firefox and Chrome, both fine.")
  compass.comment!(actor: elderbug, internal: false,
                   body: "Thanks for the quick turnaround. Checking the hours now.")
  compass.approve!(reviewer: iselda,
                   message: "Approved. The incremental redraw is genuinely clever work.",
                   justification: "A pocket map tool, confirmed working on Firefox and Chrome. " \
                                  "78 commits over three weeks, pace consistent with 11.5h. " \
                                  "Demo and README both check out on the second ship. " \
                                  "No hours discounted.")

  # update_all since ProjectEvent is read-only once saved.
  compass.events.oldest_first.each_with_index do |event, index|
    ProjectEvent.where(id: event.id).update_all(created_at: (14 - index).days.ago)
  end
  compass.update_columns(shipped_at: 8.days.ago)
end

needle = projects["Needle"]
needle.ship!(actor: by_name["Hornet"]) if needle&.draft?

crystal = projects["Crystal Heart"]
crystal.ship!(actor: by_name["Myla"]) if crystal&.draft?

# Each devlog needs the project's tracked time to have grown past the interval since the last one,
# so the first hackatime link is walked up to each devlog's hours and the real split restored after.
def seed_devlog(project, hours:, days_ago:, body:, status: :pending, reviewer: nil)
  link = project.hackatime_links.first
  link.update!(counted_seconds: (hours * 3600).to_i)
  project.hackatime_links.where.not(id: link.id).update_all(counted_seconds: 0)
  project.hackatime_links.reset

  at = days_ago.days.ago
  devlog = project.devlogs.create!(body: body)
  devlog.update_columns(created_at: at, updated_at: at)
  ProjectEvent.where(id: devlog.event&.id).update_all(created_at: at)
  if status == :approved
    devlog.update_columns(status: Devlog.statuses[:approved], reviewer_id: reviewer.id, reviewed_at: at + 1.day)
  end
  devlog
end

def seed_comment(devlog, author, body, hours_after:)
  at = devlog.created_at + hours_after.hours
  devlog.devlog_comments.create!(author: author, body: body).update_columns(created_at: at, updated_at: at)
end

def seed_like(devlog, *users)
  users.each { |user| user.like!(devlog) unless user.likes?(devlog) }
end

devlog_plan = {
  "Wayward Compass" => { status: :approved, reviewer: by_name["Iselda"], entries: [
    { hours: 11, days_ago: 9,
      body: "Finished the compass overlay and fixed the demo link. The renderer only redraws tiles that changed, and the fog of war fades back in after a minute away.",
      comments: [ [ "Hornet", "The incremental redraw is a neat trick. Does it handle backtracking?" ],
                  [ "Cornifer", "Yes, each tile remembers when it was last seen and fades if you have not been back." ],
                  [ "Myla", "Fog that fades back in is such a good touch." ] ],
      likes: %w[Hornet Myla Iselda Quirrel Elderbug] }
  ] },
  "Lumafly Lantern" => { entries: [
    { hours: 8, days_ago: 3,
      body: "The lantern now trails the cursor with a little easing instead of snapping. Added a flicker when you hold still, which took longer than the rest combined.",
      comments: [ [ "Hornet", "The flicker is lovely. Would be fun with a sound on it." ] ],
      likes: %w[Hornet Myla] }
  ] },
  "Needle" => { entries: [
    { hours: 8, days_ago: 6,
      body: "Needle can stitch two files together by matching line prefixes now. Wrote the parser twice before it stopped eating blank lines.",
      comments: [ [ "Cornifer", "Could this merge config files with comments preserved?" ],
                  [ "Hornet", "Comments survive as long as they sit on their own line. Inline ones are next." ],
                  [ "Elderbug", "Nice progress. Make sure the README shows a stitch example before you ship." ] ],
      likes: %w[Cornifer Myla Elderbug] }
  ] },
  "Crystal Heart" => { entries: [
    { hours: 8, days_ago: 10,
      body: "Set up the beat map loader and a test song. Notes spawn on time but the hit window is way too strict, so everything counts as a miss right now.",
      comments: [ [ "Cornifer", "Strict hit windows are how I learned every rhythm game. Loosen it a bit for the rest of us." ] ],
      likes: %w[Cornifer Hornet] },
    { hours: 16.5, days_ago: 2,
      body: "Hit windows are tuned and the pickaxe swings land on the beat. Added a combo counter and a screen shake on every tenth note that feels really satisfying.",
      comments: [ [ "Hornet", "Screen shake on the tenth note is a great call." ],
                  [ "Myla", "Thanks! Thinking about making the crystals crack more each combo." ] ],
      likes: %w[Cornifer Hornet Iselda Quirrel] }
  ] }
}

devlog_plan.each do |title, plan|
  project = projects[title]
  next if project.nil? || project.devlogs.any?

  split = project.hackatime_links.map { |link| [ link.id, link.counted_seconds ] }
  plan[:entries].each do |entry|
    devlog = seed_devlog(project, hours: entry[:hours], days_ago: entry[:days_ago], body: entry[:body],
                         status: plan[:status] || :pending, reviewer: plan[:reviewer])
    entry[:comments].each_with_index do |(author, body), index|
      seed_comment(devlog, by_name[author], body, hours_after: 2 + index * 5)
    end
    seed_like(devlog, *entry[:likes].map { |name| by_name[name] })
  end
  split.each { |id, seconds| HackatimeLink.where(id: id).update_all(counted_seconds: seconds) }
end

{ "Hornet" => [ "Cornifer", "Myla", "Wayward Compass" ],
  "Myla" => [ "Cornifer", "Hornet", "Needle" ],
  "Cornifer" => [ "Myla", "Crystal Heart" ],
  "Elderbug" => [ "Needle", "Crystal Heart" ] }.each do |name, targets|
  follower = by_name[name]
  targets.each do |target|
    followable = by_name[target] || projects[target]
    follower.follow!(followable) unless follower.follows?(followable)
  end
end

ShopItem.find_or_initialize_by(tutorial_reward: true).tap do |item|
  item.assign_attributes(name: "Tutorial stickers", kind: :fun, status: :active,
                         description: "This is a pack of Hack Club stickers that we'll mail to you.")
  item.save!
  ShopItemRegion.regions.each_key do |region|
    item.shop_item_regions.find_or_create_by!(region: region) { |row| row.hours = 0 }
  end
end

puts "Seeded #{User.count} users and #{Project.count} submissions."
puts "Super admins: #{User.role_super_admin.pluck(:email).join(', ')}"
puts "Reviewers: #{User.role_reviewer.pluck(:email).join(', ')}"
puts "Awaiting review: #{Project.awaiting_review.count}"
