# frozen_string_literal: true

# Development data so the app is worth looking at before any real sign-in
# happens. Idempotent — safe to re-run.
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

makers = [
  { name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER", admin: false },
  { name: "Quirrel",  email: "quirrel@example.com",  slack_id: "U0GATEKEEPER", admin: true },
  { name: "Hornet",   email: "hornet@example.com",   slack_id: "U0NEEDLE", admin: false }
].map do |attrs|
  User.find_or_initialize_by(hca_id: "ident!seed-#{attrs[:email].split('@').first}").tap do |user|
    user.assign_attributes(attrs.merge(verification_status: "verified", ysws_eligible: true))
    user.save!
  end
end

submissions = {
  "Cornifer" => [
    [ "Wayward Compass", "A pocket cartographer that redraws the map as you walk it.", %w[wayward-compass], 41_400 ],
    [ "Lumafly Lantern", "A tiny lamp that follows your cursor across the page.", %w[lantern lantern-web], 7_200 ]
  ],
  "Hornet" => [
    [ "Needle", "A terminal sewing machine for text. Stitches files together.", %w[needle], 18_000 ]
  ]
}

makers.each do |user|
  Array(submissions[user.name]).each do |title, description, links, seconds|
    project = user.projects.find_or_initialize_by(title: title)
    project.description = description
    project.bypass_submission_lock = true
    project.screenshot.attach(seeded_screenshot) if !project.screenshot.attached? && seeded_screenshot
    project.save!

    links.each_with_index do |name, index|
      link = project.hackatime_links.find_or_initialize_by(hackatime_project_name: name)
      link.update!(counted_seconds: (seconds / links.size) + index, counted_at: Time.current)
    end
  end
end

puts "Seeded #{User.count} users and #{Project.count} submissions."
puts "Admins: #{User.admins.pluck(:email).join(', ')}"
