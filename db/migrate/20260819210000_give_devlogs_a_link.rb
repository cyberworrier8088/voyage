# frozen_string_literal: true

# The other two ways to show work: a URL, and a file, which is an Active
# Storage attachment and so needs no column of its own.
class GiveDevlogsALink < ActiveRecord::Migration[8.1]
  def change
    add_column :devlogs, :link, :string
  end
end
