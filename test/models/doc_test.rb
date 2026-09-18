# frozen_string_literal: true

require "test_helper"

class DocTest < ActiveSupport::TestCase
  def doc(**attrs)
    Doc.create!({ title: "Shipping a project", heading: "Getting started", body: "Ship it.",
                  published: true }.merge(attrs))
  end

  test "the slug comes from the title unless given, and must be unique" do
    first = doc
    assert_equal "shipping-a-project", first.slug

    second = doc(slug: " Custom-Slug ")
    assert_equal "custom-slug", second.slug

    third = Doc.new(title: "Shipping a project", heading: "Getting started", body: "x")
    assert_not third.valid?
    assert_includes third.errors[:slug], "has already been taken"
  end

  test "a public doc must be for everyone" do
    reviewers_only = Doc.new(title: "Rubric", heading: "Reviewing", body: "x",
                             audience: :reviewers, public_access: true)
    assert_not reviewers_only.valid?
    assert_includes reviewers_only.errors[:public_access], "can only be set on a doc for everyone"
  end

  test "each reader sees the audiences their role earns, sorted by heading then order" do
    general = doc(title: "Rules", heading: "B guidelines", position: 2)
    first_general = doc(title: "Welcome", heading: "A start", public_access: true)
    reviewing = doc(title: "Rubric", heading: "C reviewing", audience: :reviewers)
    fulfilling = doc(title: "Packing", heading: "D fulfilment", audience: :fulfillers)
    admin_only = doc(title: "Keys", heading: "E admin", audience: :admins)
    draft = doc(title: "Draft", heading: "B guidelines", position: 1, published: false)

    assert_equal [ first_general ], Doc.visible_to(nil).to_a
    assert_equal [ first_general, general ], Doc.visible_to(create_user).to_a
    assert_equal [ first_general, general, reviewing ], Doc.visible_to(create_reviewer).to_a
    assert_equal [ first_general, general, fulfilling ], Doc.visible_to(create_user(role: :fulfiller)).to_a
    assert_equal [ first_general, draft, general, reviewing, fulfilling, admin_only ],
                 Doc.visible_to(create_user(admin: true)).to_a
  end

  test "the excerpt is the first line of prose, stripped of markdown" do
    d = doc(body: "# Heading\n\nSome **bold** words about the _thing_.\n\nMore.")
    assert_equal "Some bold words about the thing.", d.excerpt
  end
end
