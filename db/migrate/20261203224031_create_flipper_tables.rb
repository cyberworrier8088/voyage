class CreateFlipperTables < ActiveRecord::Migration[8.1]
  def change
    create_table :flipper_features do |t|
      t.string :key, null: false, index: { unique: true }
      t.timestamps
    end

    create_table :flipper_gates do |t|
      t.string :feature_key, null: false
      t.string :key, null: false
      t.text :value
      t.timestamps
    end
    add_index :flipper_gates, [ :feature_key, :key, :value ], unique: true
  end
end
