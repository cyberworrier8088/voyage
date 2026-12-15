class CreateCircuitNudges < ActiveRecord::Migration[8.1]
  def change
    create_table :circuit_nudges do |t|
      t.references :circuit, null: false, foreign_key: true
      t.references :sender, null: false, foreign_key: { to_table: :users }, index: false
      t.references :recipient, null: false, foreign_key: { to_table: :users }
      t.date :sent_on, null: false

      t.timestamps
    end

    add_index :circuit_nudges, %i[sender_id recipient_id sent_on], unique: true,
              name: "index_circuit_nudges_one_per_pair_per_day"
  end
end
