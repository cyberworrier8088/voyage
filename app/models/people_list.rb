# frozen_string_literal: true

# Hidden and suspended users are left out, so a list can be shorter than a raw follow or like count.
module PeopleList
  module_function

  def followers(user) = through_follows(:follower_id, Follow.where(followable: user))

  def following(user) = through_follows(:followable_id, Follow.where(follower: user))

  def likers(devlog)
    User.publicly_visible
        .joins("INNER JOIN likes ON likes.liker_id = users.id")
        .merge(Like.where(likeable: devlog, liker_type: "User"))
        .select("users.*, likes.created_at AS listed_at")
        .order("likes.created_at DESC")
  end

  def count(scope) = scope.except(:select, :order).count

  def through_follows(column, follows)
    User.publicly_visible
        .joins("INNER JOIN follows ON follows.#{column} = users.id")
        .merge(follows.where(follower_type: "User", followable_type: "User"))
        .select("users.*, follows.created_at AS listed_at")
        .order("follows.created_at DESC")
  end
end
