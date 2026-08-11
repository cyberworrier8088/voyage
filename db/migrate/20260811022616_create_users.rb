class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      # Identity, as issued by Hack Club Auth. `hca_id` is the OIDC `sub`
      # claim ("ident!abc123") and is the only stable key — email can change.
      t.string  :hca_id, null: false
      t.string  :email
      t.string  :name
      t.string  :slack_id
      t.string  :verification_status
      t.boolean :ysws_eligible, null: false, default: false

      t.boolean :admin, null: false, default: false

      # Hackatime connection. The token is encrypted at rest.
      t.string   :hackatime_user_id
      t.text     :hackatime_access_token
      t.text     :hackatime_refresh_token
      t.datetime :hackatime_token_expires_at
      t.string   :hackatime_username

      # Only Hackatime time logged on or after this date counts for this
      # user. Nil means "fall back to the program-wide default in settings".
      # Admin-controlled: participants cannot set their own window.
      t.date :hackatime_start_on

      t.timestamps
    end

    add_index :users, :hca_id, unique: true
    add_index :users, :email
    add_index :users, :slack_id
  end
end
