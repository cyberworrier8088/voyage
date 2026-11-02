# frozen_string_literal: true

class AddCoverToDocs < ActiveRecord::Migration[8.1]
  def change
    add_column :docs, :cover, :string
  end
end
