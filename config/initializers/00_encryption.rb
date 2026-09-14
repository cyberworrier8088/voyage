# frozen_string_literal: true

# Hackatime tokens are encrypted at rest. Keys come from the credentials file,
# then the environment; development and test fall back to keys derived from the
# app name so a clone without the master key can still connect Hackatime.
# Production gets no fallback: a missing key must fail rather than encrypt with
# a guessable one.
Rails.application.configure do
  stored = Rails.application.credentials.active_record_encryption || {}

  %i[primary_key deterministic_key key_derivation_salt].each do |name|
    value = stored[name].presence || ENV["ACTIVE_RECORD_ENCRYPTION_#{name.to_s.upcase}"].presence
    if value.blank? && !Rails.env.production?
      value = Digest::SHA256.hexdigest("#{Rails.application.class.module_parent_name}-#{Rails.env}-#{name}")[0, 32]
    end
    config.active_record.encryption.public_send(:"#{name}=", value) if value.present?
  end
end
