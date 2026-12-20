class CreateSignupStepCounts < ActiveRecord::Migration[8.1]
  def change
    create_table :signup_step_counts do |t|
      t.date :on, null: false
      t.string :key, null: false
      t.string :utm_source, null: false, default: ""
      t.integer :visitors, null: false, default: 0
    end
    add_index :signup_step_counts, %i[on key utm_source], unique: true
  end
end
