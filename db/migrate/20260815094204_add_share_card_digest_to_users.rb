# frozen_string_literal: true

# What the stored share card was drawn from. Not the card, and not a
# timestamp: the card is an Active Storage attachment, and comparing this
# against `ShareCard.digest_for(user)` is how a request knows whether the
# stored PNG is still the truth without redrawing it to find out.
class AddShareCardDigestToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :share_card_digest, :string
  end
end
