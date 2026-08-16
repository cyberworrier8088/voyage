class AddIdentityAndAirtableFieldsToUsers < ActiveRecord::Migration[8.1]
  def change
    # Claims Hack Club Auth returns and nothing read until now. Never rendered
    # to a participant or a stranger; they exist for the Airtable export and
    # the admin view.
    add_column :users, :birthday, :date
    add_column :users, :country, :string

    # Comparing this against Airtable::UserRow.digest_for(user) is how the
    # sweep knows a row is already the truth without sending it to find out.
    add_column :users, :airtable_digest, :string
    add_column :users, :airtable_synced_at, :datetime
  end
end
