# frozen_string_literal: true

module ContextHelpHelper
  def help_summary(topic)
    help_doc(topic)&.help_summary.presence || HelpTopic::TOPICS.fetch(topic)[1]
  end

  def help_detail(topic)
    help_doc(topic)&.help_detail.presence || HelpTopic::TOPICS.fetch(topic)[2]
  end

  def help_tip(topic)
    tag.span(help_summary(topic), class: "context-help__tip", aria: { hidden: true })
  end

  def help_guide_path(topic)
    return doc_path(help_doc(topic)) if help_doc(topic)

    slug = HelpTopic::TOPICS.fetch(topic)[3]
    slug && guide_slugs.include?(slug) ? doc_path(slug) : help_topic_path(topic)
  end

  def help_action(topic)
    return unless signed_in?

    destination = {
      "coins" => [ "Coin history", :coins_path ],
      "streak" => [ "Open map", :overview_path ],
      "gems" => [ "Inventory", :inventory_path ],
      "shells" => [ "Open map", :overview_path ],
      "map" => [ "Open map", :overview_path ],
      "weather" => [ "Open map", :overview_path ],
      "projects" => [ "Projects", :projects_path ],
      "shop" => [ "Shop", :shop_path ],
      "inventory" => [ "Inventory", :inventory_path ],
      "feed" => [ "Feed", :feed_path ],
      "guides" => [ "Guides", :docs_path ],
      "settings" => [ "Settings", :settings_path ],
      "notifications" => [ "Notifications", :notifications_path ]
    }[topic]
    link_to destination.first, public_send(destination.last), class: "link" if destination
  end

  def help_doc(topic) = context_help_docs[topic]

  private

  def context_help_docs
    @context_help_docs ||= Doc.visible_to(current_user).published.where.not(help_topic: nil)
                              .select(:slug, :help_topic, :help_summary, :help_detail)
                              .index_by(&:help_topic)
  end
end
