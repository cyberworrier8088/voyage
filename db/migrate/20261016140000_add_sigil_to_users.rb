# frozen_string_literal: true

class AddSigilToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :sigil, :string
    names = User::SIGILS.map { |name| connection.quote(name) }.join(", ")
    execute "UPDATE users SET sigil = (ARRAY[#{names}])[floor(random() * #{User::SIGILS.size} + 1)]"
    change_column_null :users, :sigil, false
  end

  def down
    remove_column :users, :sigil
  end
end
