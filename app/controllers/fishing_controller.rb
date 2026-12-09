# frozen_string_literal: true

# The server picks the fish, its starting weight and the bite delay when the line goes out, and
# seals them into the cast token, so the browser only reports how the reel-in went and can't read
# what's on the line before it bites.
class FishingController < ApplicationController
  # Stardew's 600–30000 ms wait at fishing level 0, halved by bait.
  BITE_MS = 300..15_000
  # Catch progress starts at 30% and fills 0.2% a frame at 60fps, so a reel-in takes at least ~5.8s.
  MIN_REEL_MS = 5_000
  CAST_TTL = 3.minutes
  # One shrink per 800 ms off the bar; a reel-in can't last long enough for more than this.
  MAX_SHRINKS = 120

  throttle to: 30, within: 1.minute, only: :cast, by: -> { current_user.id }, with: -> { head :too_many_requests }

  def cast
    fish = Fish.roll
    bite_ms = rand(BITE_MS)
    token = self.class.encryptor.encrypt_and_sign(
      { "id" => SecureRandom.uuid, "user_id" => current_user.id, "species" => fish.key,
        "grams" => fish.roll_grams(params[:power]), "bite_ms" => bite_ms, "cast_at" => Time.current.to_f },
      expires_in: CAST_TTL, purpose: :cast
    )
    render json: { token: token, bite_ms: bite_ms, difficulty: fish.difficulty, motion: fish.motion, color: fish.color }
  end

  def reel
    cast = self.class.encryptor.decrypt_and_verify(params[:token].to_s, purpose: :cast)
    return head :unprocessable_content if cast.nil? || cast["user_id"] != current_user.id
    return head :unprocessable_content if (Time.current.to_f - cast["cast_at"]) * 1000 < cast["bite_ms"] + MIN_REEL_MS

    fish = Fish.find(cast["species"])
    perfect = params[:perfect] == true
    shrinks = perfect ? 0 : params[:shrinks].to_i.clamp(0, MAX_SHRINKS)
    record = current_user.fish_catches.where(species: fish.key).maximum(:weight_grams)
    fish_catch = current_user.fish_catches.create!(
      species: fish.key, weight_grams: fish.shrink(cast["grams"], steps: shrinks, perfect: perfect),
      perfect: perfect, cast_id: cast["id"]
    )
    render json: { species: fish.name, key: fish.key, grams: fish_catch.weight_grams, color: fish.color,
                   perfect: fish_catch.perfect, record: record.nil? || fish_catch.weight_grams > record }
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    head :unprocessable_content
  rescue ActiveRecord::RecordNotUnique
    head :conflict
  end

  def self.encryptor
    @encryptor ||= ActiveSupport::MessageEncryptor.new(
      Rails.application.key_generator.generate_key("fishing", ActiveSupport::MessageEncryptor.key_len),
      serializer: JSON
    )
  end
end
