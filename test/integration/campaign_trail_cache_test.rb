require "test_helper"

class CampaignTrailCacheTest < ActionDispatch::IntegrationTest
  setup do
    @store = ActiveSupport::Cache::MemoryStore.new
    @previous = [ ActionController::Base.cache_store, ActionController::Base.perform_caching ]
    ActionController::Base.cache_store = @store
    ActionController::Base.perform_caching = true
    @campaign = create_published_campaign
    @first, @second = @campaign.steps.order(:position).to_a
  end

  teardown do
    ActionController::Base.cache_store, ActionController::Base.perform_caching = @previous
  end

  def trail_html
    get overview_path
    assert_response :success
    css_select(".map-trail").to_s
  end

  def node(step) = css_select(".map-trail__node[data-trail-index='#{step.id}']").first

  def enroll(user) = @campaign.enrollments.create!(user: user, started_at: Time.current)

  test "a repeat visit renders the trail from the cache" do
    viewer = create_veteran(username: "viewer")
    enroll(viewer)
    sign_in_as(viewer)

    first = trail_html
    renders = 0
    counter = ->(*) { renders += 1 }
    second = ActiveSupport::Notifications.subscribed(counter, "render.campaign_trail") do
      CampaignTrailComponent.prepend(Module.new { define_method(:before_render) { ActiveSupport::Notifications.instrument("render.campaign_trail"); super() } })
      trail_html
    end

    assert_equal first, second
    assert_equal 0, renders
    assert @store.instance_variable_get(:@data).keys.any? { |key| key.include?("campaign-trail") }
  end

  test "each viewer sees a crowd that counts the other player and not themselves" do
    alice = create_veteran(username: "alice")
    bob = create_veteran(username: "bob")
    enroll(alice)
    enroll(bob)

    sign_in_as(alice)
    trail_html
    assert_includes node(@first)["aria-label"], "1 other player is here"
    assert_equal [ bob.portrait_url ], css_select(".map-trail__crowd img").map { |img| img["src"] }

    delete sign_out_path
    sign_in_as(bob)
    trail_html
    assert_includes node(@first)["aria-label"], "1 other player is here"
    assert_equal [ alice.portrait_url ], css_select(".map-trail__crowd img").map { |img| img["src"] }
  end

  test "a suspended crowd member's face is removed from the cached trail" do
    viewer = create_veteran(username: "viewer")
    other = create_veteran(username: "other")
    enroll(viewer)
    enroll(other)
    sign_in_as(viewer)

    trail_html
    assert_equal 1, css_select(".map-trail__crowd img").size

    other.suspend!
    trail_html
    assert_empty css_select(".map-trail__crowd img")
  end

  test "completing a step and editing a step both change the cached trail" do
    viewer = create_veteran(username: "viewer")
    enrollment = enroll(viewer)
    sign_in_as(viewer)

    trail_html
    assert_includes node(@first)["class"], "map-trail__node--current"

    enrollment.step_completions.create!(campaign_step: @first)
    trail_html
    assert_includes node(@first)["class"], "map-trail__node--done"
    assert_includes node(@second)["class"], "map-trail__node--current"

    @second.update!(descriptor: "Ship a third thing")
    trail_html
    assert_includes node(@second)["aria-label"], "Ship a third thing"

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign-trail-cached.html"), css_select(".map-trail").to_s)
  end
end
