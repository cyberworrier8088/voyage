# frozen_string_literal: true

require "application_system_test_case"

class JournalStickersTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(name: "Cornifer")
    sign_in_as(@maker)
  end

  test "voyager and logo stickers stay greyed out until earned, then Annie's label shows after talking to her" do
    visit overview_path(book: "home")

    %w[cecil annie logo].each do |key|
      assert_selector "#home-book-page-home [data-sticker=#{key}].is-locked .home-book__sticker-lock", visible: :all
    end
    assert_no_selector "#home-book-page-home .home-book__note", visible: :all
    assert_selector "#home-book-page-weekly .home-book__note--nova", text: "that's me!", visible: :all
    screenshot "journal-stickers-locked"

    LedgerEntry.grant!(user: @maker, kind: :onboarding_completed)
    create_project(user: @maker)
    visit shop_path
    find(".shop-stage__keeper").click
    10.times do
      break if has_selector?(".choice", text: "Just browsing.", visible: :visible, wait: 1)

      find(".scene__lines").click
    end
    find(".choice", text: "Just browsing.").click
    assert_no_selector "form[data-shop-talk-target=met]", visible: :all
    20.times { @maker.reload.shopkeeper_met_at? ? break : sleep(0.1) }
    assert @maker.reload.shopkeeper_met_at?, "picking a dialogue option didn't record meeting Annie"

    visit overview_path(book: "home")

    assert_no_selector "#home-book-page-home .home-book__sticker.is-locked", visible: :all
    assert_selector ".home-book__note--cecil", text: "that's my guide, Cecil!"
    assert_selector ".home-book__note--annie", text: "Annie the shopkeeper"
    screenshot "journal-stickers-unlocked"

    click_on "Weekly"
    assert_selector ".home-book__note--nova", text: "that's me!"
    screenshot "journal-stickers-weekly"
  end
end
