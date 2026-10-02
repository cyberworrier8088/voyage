class CreateRainbows < ActiveRecord::Migration[8.1]
  def change
    create_table :rainbows do |t|
      t.bigint :slot
      t.timestamps
    end
    add_index :rainbows, :slot, unique: true
  end
end
