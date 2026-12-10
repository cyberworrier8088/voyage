# frozen_string_literal: true

# Inserted without callbacks so owners don't get a "followed you" notification for each backfilled row.
class BackfillUserFollowsFromProjectFollows < ActiveRecord::Migration[8.1]
  def up
    pairs = Follow.where(follower_type: "User", followable_type: "Project")
                  .joins("INNER JOIN projects ON projects.id = follows.followable_id")
                  .where("projects.user_id <> follows.follower_id")
                  .group("follows.follower_id", "projects.user_id")
                  .order(Arel.sql("MIN(follows.created_at)"))
                  .pluck("follows.follower_id", "projects.user_id", Arel.sql("MIN(follows.created_at)"))

    users = User.where(id: pairs.flat_map { it.first(2) }.uniq).index_by(&:id)

    pairs.each do |follower_id, owner_id, created_at|
      follower = users[follower_id]
      owner = users[owner_id]
      next unless follower && owner&.profile_visible?

      inserted = Follow.insert_all(
        [ { follower_type: "User", follower_id: follower_id, followable_type: "User", followable_id: owner_id,
            created_at: created_at } ],
        unique_by: :index_follows_on_follower_and_followable, returning: :id
      )
      next if inserted.rows.empty?

      Campaigns::Progress.record!(user: follower, kind: :follow_user, subject: owner)
      next unless Follow.exists?(follower: owner, followable: follower)

      Campaigns::Progress.record!(user: follower, kind: :mutual_follow, subject: owner)
      Campaigns::Progress.record!(user: owner, kind: :mutual_follow, subject: follower)
    end
  end

  def down; end
end
