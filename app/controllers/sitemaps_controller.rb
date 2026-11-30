# frozen_string_literal: true

class SitemapsController < ApplicationController
  skip_before_action :require_authentication!
  skip_before_action :require_hackatime_standing!
  skip_before_action :require_onboarding!
  skip_after_action :record_visit

  MAX_URLS = 50_000

  def show
    xml = Rails.cache.fetch("sitemap.xml", expires_in: 1.hour) { build_sitemap }
    render xml: xml
  end

  def robots
    render plain: <<~TXT
      User-agent: *
      Disallow: /admin
      Disallow: /review
      Disallow: /fulfilment
      Disallow: /onboarding
      Disallow: /auth

      Sitemap: #{sitemap_url}
    TXT
  end

  private

  def build_sitemap
    urls = [ root_url, college_url, feed_url, shop_url, docs_url ]
    urls += Doc.visible_to(nil).map { doc_url(it.slug) }

    remaining = MAX_URLS - urls.size
    profiles = User.publicly_visible.order(:id).limit(remaining / 2).pluck(:username, :updated_at)
    projects = Project.publicly_listed.order(:id).limit(remaining - profiles.size).pluck(:id, :updated_at)

    entries = urls.map { [ it, nil ] } +
              profiles.map { |username, at| [ profile_url(username), at ] } +
              projects.map { |id, at| [ project_url(id), at ] }

    Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
      xml.urlset(xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9") do
        entries.each do |loc, lastmod|
          xml.url do
            xml.loc(loc)
            xml.lastmod(lastmod.to_date.iso8601) if lastmod
          end
        end
      end
    end.to_xml
  end
end
