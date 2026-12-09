Rails.application.config.filter_parameters += [
  :passw, :email, :login_hint, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :phone, :name, :first_name, :last_name, :slack_id, :hca_id, :address, :city, :state, :postal_code,
  :country, :birthday, :user_note, :q, :code,
  # The fraud webhook's reason can hold internal fraud notes.
  /\Aoutcome\.reason\z/
]
