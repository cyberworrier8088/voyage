# frozen_string_literal: true

# Where the face comes from now: the Slack profile picture, rather than one of
# six silhouettes picked off a form.
#
# `avatar_url` is what the workspace last told us, kept so a later lookup can
# tell whether the picture changed without downloading it again. The picture
# itself is an Active Storage attachment (see FetchAvatarJob): the share card
# is drawn by ImageMagick against a file on disk, and a renderer that fetches
# a URL somebody else controls is not something to have on a server.
class AddAvatarToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :avatar_url, :string
  end
end
