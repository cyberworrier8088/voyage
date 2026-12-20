# frozen_string_literal: true

module HelpTopic
  TOPICS = {
    "coins" => [ "Coins", "Spend coins in the Voyage shop.",
                 "Approved work and activities earn coins. Your balance shows what you can spend and what is held.",
                 "currency" ],
    "streak" => [ "Day streak", "Count consecutive days of tracked work.",
                  "A day counts when you reach the daily Hackatime threshold. A streak freeze can save a missed day.",
                  "circuits-quests-and-streaks" ],
    "gems" => [ "Gems", "Gems are a separate Voyage reward.",
                "Some rewards pay gems. Check the shop and your inventory to see how they can be used.", "currency" ],
    "shells" => [ "Silver shells", "Silver shells are used at the arcade.",
                  "Use silver shells for arcade activities when they are available.", "currency" ],
    "map" => [ "Map", "Explore Treasure Island and its campaigns.",
               "Open a region to see its campaign, quests and available activities.", "what-is-voyage" ],
    "weather" => [ "Map weather", "Shows the current weather on Treasure Island.",
                   "Everyone on the map sees the same weather. It normally changes every 20 minutes, " \
                   "unless an admin has set a particular weather condition.", nil ],
    "projects" => [ "Projects", "Manage projects, devlogs and submissions.",
                    "Add a project, record your progress in devlogs and submit it for review when it is ready.",
                    "shipping-a-project" ],
    "shop" => [ "Shop", "Browse rewards you can buy with Voyage currency.",
                "Open an item to check its price and availability before ordering.", "currency" ],
    "inventory" => [ "Inventory", "See your rewards and shop orders.",
                     "Open your inventory to view items and the status of your orders.", "currency" ],
    "feed" => [ "Feed", "See what other Voyagers are building.",
                "Browse recent projects and devlogs from the community.", nil ],
    "guides" => [ "Guides", "Read instructions for using Voyage.",
                  "Find guides on getting started, tracking time and shipping projects.", nil ],
    "settings" => [ "Settings", "Change your account and playback preferences.",
                    "Open Settings for profile, notifications, map and playback options.", nil ],
    "notifications" => [ "Notifications", "Read updates about your activity.",
                         "Review results and other updates appear here. Open a notification to see its details.", nil ],
    "theme" => [ "Theme", "Switch between light and dark appearance.",
                 "Use the theme control to change the site appearance.", nil ],
    "level" => [ "Level", "Your level reflects your Voyage XP.",
                 "The progress bar shows how far you are from the next level.", "quests-levels-and-xp" ],
    "admin" => [ "Admin", "Open staff tools and review queues.",
                 "Available tools depend on your staff permissions.", nil ],
    "fulfilment" => [ "Fulfilment", "Open the shop order fulfilment queue.",
                      "Staff can review orders and record fulfilment in the queue.", nil ]
  }.freeze

  def self.choices = TOPICS.map { |key, (label, *)| [ label, key ] }
end
