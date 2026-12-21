# frozen_string_literal: true

require "test_helper"

class ProjectShareCardTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", experience_level: "experienced", guild: "Thorn")
    @project = create_project(user: @user, title: "Tide Tables",
                              description: "A tiny site that turns the harbour's PDF tide charts into a calendar you can subscribe to. " \
                                           "It scrapes the council page nightly and republishes the feed.")
  end

  test "a stranger gets the picture at the size the tags declare, and it is kept as the artifact" do
    get project_card_path(@project)

    assert_response :success
    assert_equal "image/png", response.media_type
    assert_equal [ ShareCard::WIDTH, ShareCard::HEIGHT ], response.body[16, 8].unpack("N2")

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.binwrite(Rails.root.join("tmp/screenshots/project-share-card.png"), response.body)
  end

  test "it is drawn once and then served from storage until the project changes" do
    get project_card_path(@project)
    first = @project.reload.share_card.blob.id

    get project_card_path(@project)
    assert_equal first, @project.reload.share_card.blob.id

    @project.update!(title: "Tide Tables 2")
    get project_card_path(@project)
    assert_not_equal first, @project.reload.share_card.blob.id
  end

  test "a stored card whose file is gone from storage is drawn again" do
    get project_card_path(@project)
    blob = @project.reload.share_card.blob
    blob.service.delete(blob.key)

    get project_card_path(@project), headers: { "If-None-Match" => "" }

    assert_response :success
    assert_equal "image/png", response.media_type
    assert_not_equal blob.id, @project.reload.share_card.blob.id
  end

  test "a card only its owner may see is not kept by a shared cache" do
    get project_card_path(@project)
    assert_includes response.headers["Cache-Control"], "public"

    @user.update_column(:username, nil)
    sign_in_as(@user)
    get project_card_path(@project)

    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "a suspended owner's project card is not there" do
    @user.update!(suspended_at: Time.current)

    get project_card_path(@project)

    assert_response :not_found
  end
end
