class CreateFunnelEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :funnel_events do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :key, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :occurred_at, null: false
    end
    add_index :funnel_events, %i[user_id key], unique: true
    add_index :funnel_events, %i[key occurred_at]
  end
end
