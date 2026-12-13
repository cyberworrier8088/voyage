# frozen_string_literal: true

# Converts the Unicode letters that spam uses to look like a different font (𝐛𝐨𝐥𝐝, 𝓼𝓬𝓻𝓲𝓹𝓽, ｆｕｌｌｗｉｄｔｈ,
# ⓒⓘⓡⓒⓛⓔⓓ) back to plain letters, and trims zalgo stacks of combining marks.
# CRLF becomes LF, because a textarea's maxlength counts a line break as one character but submits two.
module StyledText
  # Only these blocks are converted: NFKC on the whole string would also rewrite x², ™, … and CJK
  # punctuation, which people use on purpose.
  STYLED = /[\u{1D400}-\u{1D7FF}\u{FF10}-\u{FF19}\u{FF21}-\u{FF3A}\u{FF41}-\u{FF5A}\u{2100}-\u{214F}\u{2460}-\u{24FF}\u{1F100}-\u{1F1FF}]/
  # Vietnamese and Thai stack at most two marks on a letter.
  MAX_MARKS = 3

  def self.plain(text)
    return text unless text.is_a?(String) && text.valid_encoding?

    text.gsub("\r\n", "\n")
        .unicode_normalize(:nfc)
        .gsub(STYLED) { |char| (folded = char.unicode_normalize(:nfkc)).match?(/\A[A-Za-z0-9]\z/) ? folded : char }
        .gsub(/(\p{Mn}{#{MAX_MARKS}})\p{Mn}+/, '\1')
  end
end
