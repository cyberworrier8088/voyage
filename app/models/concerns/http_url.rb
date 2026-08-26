# frozen_string_literal: true

# The one URL shape the app accepts for anything a visitor can end up
# navigating to. Anchored at both ends on purpose: Ruby's ^/$ and a bare \A
# match per line, so without the \z a newline is enough to smuggle a second
# scheme ("https://ok.example\njavascript:alert(1)") past a check that reads
# as fine.
module HttpUrl
  FORMAT = %r{\Ahttps?://[^\s]+\z}i
  MESSAGE = "must be a single http:// or https:// URL"
end
