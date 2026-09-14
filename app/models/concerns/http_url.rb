# frozen_string_literal: true

# Anchored at both ends on purpose: without the \z, a newline could smuggle a second scheme ("https://ok.example\njavascript:alert(1)") past a check that reads as fine.
module HttpUrl
  FORMAT = %r{\Ahttps?://[^\s]+\z}i
  MESSAGE = "must be a single http:// or https:// URL"
end
