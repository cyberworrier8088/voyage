# frozen_string_literal: true

# The server picks the fish, its starting weight and the bite delay when the line goes out, and
# signs them into the cast token, so the browser only reports how the reel-in went.
class FishingController < ApplicationController
  # Stardew's 600–30000 ms wait at fishing level 0, halved by bait.
  BITE_MS = 300..15_000
  # Catch progress starts at 30% and fills 0.2% a frame at 60fps, so a reel-in takes at least ~5.8s.
  MIN_REEL_MS = 5_000
  CAST_TTL = 3.minutes

  throttle to: 30, within: 1.minute, only: :cast, with: -> { head :too_many_requests }

  def cast
    fish = Fish.roll
    bite_ms = rand(BITE_MS)
    token = verifier.generate({ "id" => SecureRandom.uuid, "species" => fish.key,
                                "grams" => fish.roll_grams(params[:power]), "bite_ms" => bite_ms,
                                "cast_at" => Time.current.to_f }, expires_in: CAST_TTL, purpose: :cast)
    render json: { token: token, bite_ms: bite_ms, difficulty: fish.difficulty, motion: fish.motion, color: fish.color }
  end

  def reel
    cast = verifier.verified(params[:token].to_s, purpose: :cast)
    return head :unprocessable_content unless cast
    return head :unprocessable_content if (Time.current.to_f - cast["cast_at"]) * 1000 < cast["bite_ms"] + MIN_REEL_MS

    fish = Fish.find(cast["species"])
    perfect = params[:perfect] == true
    record = current_user.fish_catches.where(species: fish.key).maximum(:weight_grams)
    fish_catch = current_user.fish_catches.create!(
      species: fish.key, weight_grams: fish.shrink(cast["grams"], steps: params[:shrinks], perfect: perfect),
      perfect: perfect, cast_id: cast["id"]
    )
    render json: { species: fish.name, key: fish.key, grams: fish_catch.weight_grams, color: fish.color,
                   perfect: fish_catch.perfect, record: record.nil? || fish_catch.weight_grams > record }
  rescue ActiveRecord::RecordNotUnique
    head :conflict
  end

  private

  def verifier = Rails.application.message_verifier(:fishing)
end
