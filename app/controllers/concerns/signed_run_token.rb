# frozen_string_literal: true

# Seals a game run's server-chosen state into a token the browser hands back when the run ends.
module SignedRunToken
  extend ActiveSupport::Concern

  class_methods do
    # Changing the salt invalidates every token already handed out.
    def signed_run_token_salt(salt)
      @signed_run_token_salt = salt
    end

    def encryptor
      @encryptor ||= ActiveSupport::MessageEncryptor.new(
        Rails.application.key_generator.generate_key(@signed_run_token_salt, ActiveSupport::MessageEncryptor.key_len),
        serializer: JSON
      )
    end
  end

  private

  def issue(payload, purpose:, expires_in:)
    self.class.encryptor.encrypt_and_sign(payload, purpose: purpose, expires_in: expires_in)
  end

  def read(token, purpose:)
    self.class.encryptor.decrypt_and_verify(token.to_s, purpose: purpose)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end
end
