# frozen_string_literal: true

require "test_helper"

class DocTest < ActiveSupport::TestCase
  def doc(**attrs)
    Doc.create!({ title: "Shipping a project", heading: "Getting started", body: "Ship it.",
                  published: true }.merge(attrs))
  end

  test "the excerpt is the first line of prose, stripped of markdown" do
    d = doc(body: "# Heading\n\nSome **bold** words about the _thing_.\n\nMore.")
    assert_equal "Some bold words about the thing.", d.excerpt
  end
end
